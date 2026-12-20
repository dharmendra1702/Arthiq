import 'dart:async';

import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../l10n/strings.dart';

/// Turns on the daily background check for a newer Arthiq. When one is found
/// while the app is closed (or the phone was offline until later), Android
/// shows a notification; tapping it opens Arthiq, which offers the update.
class UpdateNotify {
  static const _ch = MethodChannel('arthiq/updates');
  static const _askedKey = 'notif_asked';

  /// Asks for notification permission once, then sets the daily check. The
  /// words of the notification are saved in the person's language.
  static Future<void> start() async {
    if (!kCloudOn) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final status = await Permission.notification.status;
      if (!status.isGranted && !(prefs.getBool(_askedKey) ?? false)) {
        await prefs.setBool(_askedKey, true);
        await Permission.notification.request();
      }
      await _ch.invokeMethod<void>('schedule', {
        'url': kSupabaseUrl,
        'key': kSupabaseKey,
        'title': tr('Arthiq {} is ready to install'),
        'body': tr('Tap to see what is new and update.'),
        'channel': tr('App updates'),
      });
    } catch (_) {
      // No channel on this build (for example a desktop test): nothing to do.
    }
  }
}
