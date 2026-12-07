# Privacy & Security

- **No servers.** No analytics, no crash reporting SDKs, no ads. The `INTERNET` permission is used only for optional Google Drive backup and the update check.
- **SMS stay on-device.** Only financial SMS are stored, and the raw body can be purged after parsing (a setting).
- **Encryption at rest:** SQLCipher DB with a random 256-bit key in Android Keystore via `flutter_secure_storage` (P1).
- **App lock:** biometric or a 4–6 digit PIN (stored as a salted hash). Locks on background after N seconds.
- **Backups** are AES-GCM encrypted with a user passphrase before leaving the device. Without the passphrase, a backup is unrecoverable; say so clearly in the UI.
- **Screenshots:** optional `FLAG_SECURE` toggle.
- **Sharing statements** only shares what the user selects (one person's dues), never the whole DB.
- **Repo hygiene:** never commit the keystore, `key.properties`, real SMS fixtures with unmasked account numbers, or `google-services.json`. All are in `.gitignore`.
