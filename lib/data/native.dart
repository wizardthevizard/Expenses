import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/services.dart';

class RawSms {
  final int id;
  final String sender;
  final String body;
  final DateTime at;
  const RawSms(this.id, this.sender, this.body, this.at);
}

/// Thin wrapper over the Kotlin side (MainActivity.kt).
class Native {
  Native._();
  static const _ch = MethodChannel('tabs/native');

  /// Fires when an SMS arrives while the app is open.
  static final StreamController<void> smsArrived = StreamController<void>.broadcast();

  /// Fires when the user taps a "review" notification.
  static final StreamController<void> openReview = StreamController<void>.broadcast();

  /// Fires when the home-screen widget's "+" is tapped.
  static final StreamController<void> openAdd = StreamController<void>.broadcast();

  /// Fires when a notification asks to open a screen (e.g. "recap").
  static final StreamController<String> openTarget = StreamController<String>.broadcast();

  static void init() {
    _ch.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'smsArrived':
          smsArrived.add(null);
        case 'openReview':
          openReview.add(null);
        case 'openAdd':
          openAdd.add(null);
        case 'openTarget':
          if (call.arguments is String) openTarget.add(call.arguments as String);
      }
      return null;
    });
  }

  static Future<T?> _call<T>(String m, [Map<String, Object?>? args]) async {
    try {
      return await _ch.invokeMethod<T>(m, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  static Future<bool> hasSmsPermission() async => (await _call<bool>('hasSmsPermission')) ?? false;
  static Future<bool> requestSmsPermission() async => (await _call<bool>('requestSmsPermission')) ?? false;
  static Future<bool> requestNotificationPermission() async =>
      (await _call<bool>('requestNotificationPermission')) ?? false;
  static Future<void> openAppSettings() => _call('openAppSettings');

  /// Reads SMS from the inbox received after [since].
  static Future<List<RawSms>> readInbox(DateTime since) async {
    final list = await _call<List<Object?>>('readInbox', {'since': since.millisecondsSinceEpoch});
    if (list == null) return const [];
    return list.whereType<Map<Object?, Object?>>().map((m) {
      return RawSms(
        (m['id'] as num).toInt(),
        (m['address'] as String?) ?? '',
        (m['body'] as String?) ?? '',
        DateTime.fromMillisecondsSinceEpoch((m['date'] as num).toInt()),
      );
    }).toList();
  }

  /// Whether the app was launched from a "review" notification.
  static Future<bool> launchedForReview() async => (await _call<bool>('launchedForReview')) ?? false;

  static Future<bool> launchedForAdd() async => (await _call<bool>('launchedForAdd')) ?? false;

  /// Screen a notification asked for when it launched the app ("recap"), if any.
  static Future<String?> launchedTarget() => _call<String>('launchedTarget');

  /// The category picked from a payment notification's buttons for the SMS
  /// with this [key] (see javaHash). Removes it once read.
  static Future<int?> takePick(String key) => _call<int>('takePick', {'key': key});

  /// Categories offered as buttons on payment notifications. JSON lists of {id, name}.
  static Future<void> setQuickCats(String outJson, String inJson) =>
      _call('setQuickCats', {'out': outJson, 'in': inJson});

  /// Spending-alert limits (paise, 0 = off) and today's spend so far.
  static Future<void> syncAlerts({required int daily, required int big, required String day, required int spent}) =>
      _call('syncAlerts', {'daily': daily, 'big': big, 'day': day, 'spent': spent});

  /// Posts a notification now. [open] names a screen to open when tapped.
  static Future<void> notify(int id, String title, String text, {String? open}) =>
      _call('notify', {'id': id, 'title': title, 'text': text, 'open': open});

  /// Updates the home-screen widget text.
  static Future<void> updateWidget(String amount, String label) =>
      _call('updateWidget', {'amount': amount, 'label': label});

  /// Asks where to save a text file (CSV etc.). True if saved.
  static Future<bool> saveFile(String name, String mime, String content) async =>
      (await _call<bool>('saveFile', {'name': name, 'mime': mime, 'content': content})) ?? false;

  /// Saves a PNG to Pictures/Tabs and opens the share sheet. False if not possible (Android < 10).
  static Future<bool> shareImage(Uint8List bytes, String name, {String text = ''}) async =>
      (await _call<bool>('shareImage', {'bytes': bytes, 'name': name, 'text': text})) ?? false;

  /// Opens the contact picker. Returns {name, phone} or null.
  static Future<Map<String, String>?> pickContact() async {
    final m = await _call<Map<Object?, Object?>>('pickContact');
    if (m == null) return null;
    return {'name': (m['name'] as String?) ?? '', 'phone': (m['phone'] as String?) ?? ''};
  }

  /// Replaces the scheduled local reminders. Each item: {id, title, text, at}.
  static Future<void> setReminders(String json) => _call('setReminders', {'json': json});

  static Future<void> setNotify(bool on) => _call('setNotify', {'on': on});

  static Future<void> shareText(String text) => _call('shareText', {'text': text});
  static Future<bool> openUrl(String url) async => (await _call<bool>('openUrl', {'url': url})) ?? false;

  /// Shows the device lock screen (PIN / pattern / fingerprint). True if passed
  /// or if the device has no lock set.
  /// True while the unlock prompt is showing, so the app doesn't re-lock itself.
  static bool authInProgress = false;

  static Future<bool> authenticate() async {
    authInProgress = true;
    try {
      return (await _call<bool>('authenticate')) ?? true;
    } finally {
      authInProgress = false;
    }
  }
  static Future<bool> deviceSecure() async => (await _call<bool>('deviceSecure')) ?? false;

  /// Encrypts [json] with [password] and asks the user where to save it.
  static Future<bool> exportBackup(String fileName, String json, String password) async =>
      (await _call<bool>('exportBackup', {'name': fileName, 'json': json, 'password': password})) ?? false;

  /// Lets the user pick a backup file and decrypts it. Throws on a wrong password.
  static Future<String?> importBackup(String password) async {
    try {
      return await _ch.invokeMethod<String>('importBackup', {'password': password});
    } on PlatformException catch (e) {
      throw BackupException(e.message ?? 'Could not read backup');
    } on MissingPluginException {
      return null;
    }
  }
}

class BackupException implements Exception {
  final String message;
  BackupException(this.message);
  @override
  String toString() => message;
}
