package com.wizardthevizard.tabs

import android.Manifest
import android.app.Activity
import android.app.KeyguardManager
import android.content.ContentValues
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.ContactsContract
import android.provider.MediaStore
import android.provider.Settings
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.security.SecureRandom
import javax.crypto.Cipher
import javax.crypto.SecretKeyFactory
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.PBEKeySpec
import javax.crypto.spec.SecretKeySpec

class MainActivity : FlutterFragmentActivity() {

    companion object {
        @Volatile
        var channel: MethodChannel? = null
        private const val REQ_SMS = 101
        private const val REQ_NOTIF = 102
        private const val REQ_EXPORT = 202
        private const val REQ_IMPORT = 203
        private const val REQ_CONTACT = 204
        private val MAGIC = "TABS1".toByteArray(Charsets.UTF_8)

        fun notifySmsArrived() {
            Handler(Looper.getMainLooper()).post { channel?.invokeMethod("smsArrived", null) }
        }
    }

    private val main = Handler(Looper.getMainLooper())
    private var pendingResult: MethodChannel.Result? = null
    private var pendingExport: ByteArray? = null
    private var pendingPassword: String? = null
    private var launchedForReview = false
    private var launchedForAdd = false
    private var launchedTarget: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        launchedForReview = intent?.getBooleanExtra("openReview", false) == true
        launchedForAdd = intent?.getBooleanExtra("openAdd", false) == true
        launchedTarget = intent?.getStringExtra("openTarget")
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getBooleanExtra("openReview", false)) {
            channel?.invokeMethod("openReview", null)
        }
        if (intent.getBooleanExtra("openAdd", false)) {
            channel?.invokeMethod("openAdd", null)
        }
        intent.getStringExtra("openTarget")?.let { channel?.invokeMethod("openTarget", it) }
    }

    override fun onDestroy() {
        channel = null
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val ch = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tabs/native")
        channel = ch
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "hasSmsPermission" -> result.success(hasSms())
                "requestSmsPermission" -> {
                    if (hasSms()) {
                        result.success(true)
                    } else {
                        pendingResult = result
                        requestPermissions(
                            arrayOf(Manifest.permission.READ_SMS, Manifest.permission.RECEIVE_SMS),
                            REQ_SMS
                        )
                    }
                }
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT < 33 ||
                        checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED
                    ) {
                        result.success(true)
                    } else {
                        pendingResult = result
                        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQ_NOTIF)
                    }
                }
                "openAppSettings" -> {
                    val i = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
                    i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    startActivity(i)
                    result.success(true)
                }
                "readInbox" -> {
                    val since = (call.argument<Number>("since") ?: 0).toLong()
                    Thread {
                        val list = try {
                            readInbox(since)
                        } catch (e: Exception) {
                            emptyList<Map<String, Any>>()
                        }
                        main.post { result.success(list) }
                    }.start()
                }
                "launchedForReview" -> {
                    val v = launchedForReview
                    launchedForReview = false
                    result.success(v)
                }
                "setNotify" -> {
                    val on = call.argument<Boolean>("on") ?: true
                    getSharedPreferences("tabs", Context.MODE_PRIVATE).edit().putBoolean("notify", on).apply()
                    result.success(true)
                }
                "launchedForAdd" -> {
                    val v = launchedForAdd
                    launchedForAdd = false
                    result.success(v)
                }
                "updateWidget" -> {
                    getSharedPreferences("tabs", Context.MODE_PRIVATE).edit()
                        .putString("w_amount", call.argument<String>("amount") ?: "")
                        .putString("w_label", call.argument<String>("label") ?: "")
                        .apply()
                    TabsWidget.updateAll(this)
                    result.success(true)
                }
                "saveFile" -> {
                    pendingExport = (call.argument<String>("content") ?: "").toByteArray(Charsets.UTF_8)
                    pendingResult = result
                    val i = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = call.argument<String>("mime") ?: "text/plain"
                        putExtra(Intent.EXTRA_TITLE, call.argument<String>("name") ?: "tabs.txt")
                    }
                    startActivityForResult(i, REQ_EXPORT)
                }
                "shareImage" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val name = call.argument<String>("name") ?: "tabs-statement.png"
                    if (bytes == null || Build.VERSION.SDK_INT < 29) {
                        result.success(false)
                    } else {
                        try {
                            val values = ContentValues().apply {
                                put(MediaStore.Images.Media.DISPLAY_NAME, name)
                                put(MediaStore.Images.Media.MIME_TYPE, "image/png")
                                put(MediaStore.Images.Media.RELATIVE_PATH, "Pictures/Tabs")
                            }
                            val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                            if (uri == null) {
                                result.success(false)
                            } else {
                                contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                                val share = Intent(Intent.ACTION_SEND).apply {
                                    type = "image/png"
                                    putExtra(Intent.EXTRA_STREAM, uri)
                                    putExtra(Intent.EXTRA_TEXT, call.argument<String>("text") ?: "")
                                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                                }
                                startActivity(Intent.createChooser(share, null))
                                result.success(true)
                            }
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                }
                "pickContact" -> {
                    pendingResult = result
                    try {
                        startActivityForResult(
                            Intent(Intent.ACTION_PICK, ContactsContract.CommonDataKinds.Phone.CONTENT_URI), REQ_CONTACT
                        )
                    } catch (e: ActivityNotFoundException) {
                        finishPending(null)
                    }
                }
                "launchedTarget" -> {
                    val v = launchedTarget
                    launchedTarget = null
                    result.success(v)
                }
                "takePick" -> result.success(Alerts.takePick(this, call.argument<String>("key") ?: ""))
                "setQuickCats" -> {
                    getSharedPreferences("tabs", Context.MODE_PRIVATE).edit()
                        .putString("quick_out", call.argument<String>("out") ?: "[]")
                        .putString("quick_in", call.argument<String>("in") ?: "[]")
                        .apply()
                    result.success(true)
                }
                "syncAlerts" -> {
                    Alerts.configure(
                        this,
                        (call.argument<Number>("daily") ?: 0).toLong(),
                        (call.argument<Number>("big") ?: 0).toLong(),
                        call.argument<String>("day") ?: "",
                        (call.argument<Number>("spent") ?: 0).toLong()
                    )
                    result.success(true)
                }
                "notify" -> {
                    Alerts.post(
                        this,
                        (call.argument<Number>("id") ?: 1).toInt(),
                        call.argument<String>("title") ?: "",
                        call.argument<String>("text") ?: "",
                        call.argument<String>("open")
                    )
                    result.success(true)
                }
                "setReminders" -> {
                    Reminders.save(this, call.argument<String>("json") ?: "[]")
                    result.success(true)
                }
                "shareText" -> {
                    val i = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, call.argument<String>("text") ?: "")
                    }
                    startActivity(Intent.createChooser(i, null))
                    result.success(true)
                }
                "openUrl" -> {
                    val url = call.argument<String>("url") ?: ""
                    try {
                        val i = Intent(Intent.ACTION_VIEW, Uri.parse(url))
                        i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        if (url.startsWith("upi:")) {
                            startActivity(Intent.createChooser(i, "Pay with"))
                        } else {
                            startActivity(i)
                        }
                        result.success(true)
                    } catch (e: ActivityNotFoundException) {
                        result.success(false)
                    }
                }
                "deviceSecure" -> {
                    val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
                    result.success(km.isDeviceSecure)
                }
                "authenticate" -> authenticate(result)
                "exportBackup" -> {
                    val json = call.argument<String>("json") ?: ""
                    val pw = call.argument<String>("password") ?: ""
                    val name = call.argument<String>("name") ?: "tabs-backup.tabsbackup"
                    pendingResult = result
                    Thread {
                        val bytes = try {
                            encrypt(json.toByteArray(Charsets.UTF_8), pw)
                        } catch (e: Exception) {
                            null
                        }
                        main.post {
                            if (bytes == null) {
                                finishPending(false)
                            } else {
                                pendingExport = bytes
                                val i = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                                    addCategory(Intent.CATEGORY_OPENABLE)
                                    type = "application/octet-stream"
                                    putExtra(Intent.EXTRA_TITLE, name)
                                }
                                startActivityForResult(i, REQ_EXPORT)
                            }
                        }
                    }.start()
                }
                "importBackup" -> {
                    pendingPassword = call.argument<String>("password") ?: ""
                    pendingResult = result
                    val i = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "*/*"
                    }
                    startActivityForResult(i, REQ_IMPORT)
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun hasSms(): Boolean =
        checkSelfPermission(Manifest.permission.READ_SMS) == PackageManager.PERMISSION_GRANTED &&
            checkSelfPermission(Manifest.permission.RECEIVE_SMS) == PackageManager.PERMISSION_GRANTED

    private fun finishPending(value: Any?) {
        val r = pendingResult
        pendingResult = null
        r?.success(value)
    }

    private fun readInbox(since: Long): List<Map<String, Any>> {
        if (!hasSms()) return emptyList()
        val out = ArrayList<Map<String, Any>>()
        val cursor = contentResolver.query(
            Uri.parse("content://sms/inbox"),
            arrayOf("_id", "address", "body", "date"),
            "date > ?",
            arrayOf(since.toString()),
            "date ASC"
        ) ?: return out
        cursor.use { c ->
            val iId = c.getColumnIndexOrThrow("_id")
            val iAddr = c.getColumnIndexOrThrow("address")
            val iBody = c.getColumnIndexOrThrow("body")
            val iDate = c.getColumnIndexOrThrow("date")
            while (c.moveToNext() && out.size < 20000) {
                out.add(
                    hashMapOf(
                        "id" to c.getLong(iId),
                        "address" to (c.getString(iAddr) ?: ""),
                        "body" to (c.getString(iBody) ?: ""),
                        "date" to c.getLong(iDate)
                    )
                )
            }
        }
        return out
    }

    @Suppress("DEPRECATION")
    private fun authenticate(result: MethodChannel.Result) {
        val km = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        if (!km.isDeviceSecure) {
            result.success(true)
            return
        }
        var answered = false
        fun answer(ok: Boolean) {
            if (answered) return
            answered = true
            result.success(ok)
        }
        val executor = java.util.concurrent.Executor { r -> main.post(r) }
        val prompt = BiometricPrompt(this, executor, object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(res: BiometricPrompt.AuthenticationResult) = answer(true)
            override fun onAuthenticationError(errorCode: Int, errString: CharSequence) = answer(false)
        })
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle("Unlock Tabs")
            .setSubtitle("Use your fingerprint, face or screen lock")
        if (Build.VERSION.SDK_INT >= 30) {
            info.setAllowedAuthenticators(
                BiometricManager.Authenticators.BIOMETRIC_WEAK or BiometricManager.Authenticators.DEVICE_CREDENTIAL
            )
        } else {
            info.setDeviceCredentialAllowed(true)
        }
        try {
            prompt.authenticate(info.build())
        } catch (e: Exception) {
            answer(false)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == REQ_SMS || requestCode == REQ_NOTIF) {
            val ok = grantResults.isNotEmpty() && grantResults.all { it == PackageManager.PERMISSION_GRANTED }
            finishPending(ok)
        }
    }

    @Deprecated("Uses the classic activity result API")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQ_CONTACT -> {
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) {
                    finishPending(null)
                    return
                }
                var out: HashMap<String, String>? = null
                try {
                    contentResolver.query(
                        uri,
                        arrayOf(
                            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                            ContactsContract.CommonDataKinds.Phone.NUMBER
                        ),
                        null, null, null
                    )?.use { c ->
                        if (c.moveToFirst()) {
                            out = hashMapOf(
                                "name" to (c.getString(0) ?: ""),
                                "phone" to (c.getString(1) ?: "")
                            )
                        }
                    }
                } catch (e: Exception) {
                    out = null
                }
                finishPending(out)
            }
            REQ_EXPORT -> {
                val bytes = pendingExport
                pendingExport = null
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null || bytes == null) {
                    finishPending(false)
                    return
                }
                Thread {
                    val ok = try {
                        contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes) }
                        true
                    } catch (e: Exception) {
                        false
                    }
                    main.post { finishPending(ok) }
                }.start()
            }
            REQ_IMPORT -> {
                val pw = pendingPassword ?: ""
                pendingPassword = null
                val uri = data?.data
                if (resultCode != Activity.RESULT_OK || uri == null) {
                    finishPending(null)
                    return
                }
                Thread {
                    var json: String? = null
                    var err: String? = null
                    try {
                        val bytes = contentResolver.openInputStream(uri)?.use { it.readBytes() }
                        if (bytes == null) {
                            err = "Could not open the file"
                        } else {
                            json = String(decrypt(bytes, pw), Charsets.UTF_8)
                        }
                    } catch (e: Exception) {
                        err = "Wrong password, or this isn't a Tabs backup"
                    }
                    main.post {
                        val r = pendingResult
                        pendingResult = null
                        if (err != null) r?.error("BACKUP", err, null) else r?.success(json)
                    }
                }.start()
            }
        }
    }

    // ------------------------------------------------------------ crypto
    private fun key(pw: String, salt: ByteArray): SecretKeySpec {
        val f = SecretKeyFactory.getInstance("PBKDF2WithHmacSHA256")
        val spec = PBEKeySpec(pw.toCharArray(), salt, 120_000, 256)
        return SecretKeySpec(f.generateSecret(spec).encoded, "AES")
    }

    private fun encrypt(plain: ByteArray, pw: String): ByteArray {
        val rnd = SecureRandom()
        val salt = ByteArray(16).also { rnd.nextBytes(it) }
        val iv = ByteArray(12).also { rnd.nextBytes(it) }
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.ENCRYPT_MODE, key(pw, salt), GCMParameterSpec(128, iv))
        return MAGIC + salt + iv + c.doFinal(plain)
    }

    private fun decrypt(data: ByteArray, pw: String): ByteArray {
        require(data.size > MAGIC.size + 28) { "too short" }
        require(data.copyOfRange(0, MAGIC.size).contentEquals(MAGIC)) { "not a backup" }
        var o = MAGIC.size
        val salt = data.copyOfRange(o, o + 16); o += 16
        val iv = data.copyOfRange(o, o + 12); o += 12
        val c = Cipher.getInstance("AES/GCM/NoPadding")
        c.init(Cipher.DECRYPT_MODE, key(pw, salt), GCMParameterSpec(128, iv))
        return c.doFinal(data.copyOfRange(o, data.size))
    }
}
