import 'dart:async';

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

  static void init() {
    _ch.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'smsArrived':
          smsArrived.add(null);
        case 'openReview':
          openReview.add(null);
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

  /// Replaces the scheduled local reminders. Each item: {id, title, text, at}.
  static Future<void> setReminders(String json) => _call('setReminders', {'json': json});

  static Future<void> setNotify(bool on) => _call('setNotify', {'on': on});

  static Future<void> shareText(String text) => _call('shareText', {'text': text});
  static Future<bool> openUrl(String url) async => (await _call<bool>('openUrl', {'url': url})) ?? false;

  /// Shows the device lock screen (PIN / pattern / fingerprint). True if passed
  /// or if the device has no lock set.
  static Future<bool> authenticate() async => (await _call<bool>('authenticate')) ?? true;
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
