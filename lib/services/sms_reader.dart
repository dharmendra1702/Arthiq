import 'dart:io';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../config.dart';
import 'lock_hold.dart';

class RawSms {
  final String sender;
  final String body;
  final DateTime date;
  const RawSms(this.sender, this.body, this.date);
}

/// What this install knows about SMS access, for the "SMS not turning on?" help.
class SmsDiag {
  /// READ_SMS is listed in this install's manifest.
  final bool declared;

  /// The person has allowed it.
  final bool granted;

  /// Android API level (33 is Android 13).
  final int sdk;
  const SmsDiag(this.declared, this.granted, this.sdk);
}

/// Reads the SMS inbox through a tiny native bridge (MainActivity.kt).
/// Nothing is sent anywhere: messages are read, parsed and discarded.
class SmsReader {
  static const _channel = MethodChannel('arthiq/sms');

  static bool get supported => Platform.isAndroid && kSmsEnabled;

  static Future<bool> hasPermission() async {
    if (!supported) return false;
    return (await Permission.sms.status).isGranted;
  }

  static Future<bool> requestPermission() async {
    if (!supported) return false;
    return (await LockHold.run(() => Permission.sms.request())).isGranted;
  }

  static Future<bool> permanentlyDenied() async {
    if (!supported) return false;
    return Permission.sms.isPermanentlyDenied;
  }

  static Future<void> openSettings() async {
    await openAppSettings();
  }

  /// Null when the native side cannot answer (an older install).
  static Future<SmsDiag?> diagnose() async {
    if (!Platform.isAndroid) return null;
    try {
      final m = await _channel.invokeMapMethod<String, dynamic>('diagnose');
      if (m == null) return null;
      return SmsDiag(
        m['declared'] == true,
        m['granted'] == true,
        (m['sdk'] as num?)?.toInt() ?? 0,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// Inbox messages newer than [since] (epoch millis), newest first.
  static Future<List<RawSms>> readInbox({
    required int since,
    int limit = 600,
  }) async {
    if (!supported) return const [];
    try {
      final raw = await _channel.invokeListMethod<Map<dynamic, dynamic>>(
        'readInbox',
        {'since': since, 'limit': limit},
      );
      return [
        for (final m in raw ?? const <Map<dynamic, dynamic>>[])
          RawSms(
            (m['address'] as String?) ?? '',
            (m['body'] as String?) ?? '',
            DateTime.fromMillisecondsSinceEpoch((m['date'] as num).toInt()),
          ),
      ];
    } on PlatformException {
      return const [];
    } on MissingPluginException {
      return const [];
    }
  }
}
