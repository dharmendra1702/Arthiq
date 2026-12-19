import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../state/app_state.dart';
import 'backup.dart';
import 'drive_backup.dart';
import 'screen_secure.dart';

enum BackupFreq { off, daily, weekly, monthly }

/// Automatic Drive backup, like WhatsApp: daily, weekly or monthly.
///
/// It runs when Arthiq is opened or comes back to the screen and a backup is
/// due. It never opens a Google screen: if Google needs you again, it stops
/// and the Google Drive backup screen says so.
class AutoBackup {
  static const _kFreq = 'abFreq', _kWifi = 'abWifiOnly', _kLast = 'abLast';
  static const _kTry = 'abTry', _kErr = 'abErr';
  static const retryAfter = Duration(hours: 6);
  static bool _running = false;

  static Future<BackupFreq> freq() async {
    final p = await SharedPreferences.getInstance();
    return BackupFreq.values.firstWhere((f) => f.name == p.getString(_kFreq),
        orElse: () => BackupFreq.off);
  }

  static Future<void> setFreq(BackupFreq f) async =>
      (await SharedPreferences.getInstance()).setString(_kFreq, f.name);

  /// Wi-Fi only is the default, so mobile data is never used unless allowed.
  static Future<bool> wifiOnly() async =>
      (await SharedPreferences.getInstance()).getString(_kWifi) != '0';

  static Future<void> setWifiOnly(bool v) async =>
      (await SharedPreferences.getInstance()).setString(_kWifi, v ? '1' : '0');

  static Future<DateTime?> lastBackup() async {
    final p = await SharedPreferences.getInstance();
    return DateTime.tryParse(p.getString(_kLast) ?? '')?.toLocal();
  }

  static Future<String?> lastError() async {
    final e = (await SharedPreferences.getInstance()).getString(_kErr);
    return (e == null || e.isEmpty) ? null : e;
  }

  /// True when the chosen schedule says a backup should be made now.
  static bool isDue(BackupFreq f, DateTime? last, DateTime now) {
    if (f == BackupFreq.off) return false;
    if (last == null) return true;
    switch (f) {
      case BackupFreq.daily:
        return DateTime(now.year, now.month, now.day)
            .isAfter(DateTime(last.year, last.month, last.day));
      case BackupFreq.weekly:
        return now.difference(last) >= const Duration(days: 7);
      case BackupFreq.monthly:
        return now.difference(last) >= const Duration(days: 30);
      case BackupFreq.off:
        return false;
    }
  }

  /// Runs a backup if one is due and the connection allows it. Never throws.
  /// [force] is the "Back up now" button: it skips the schedule and may show
  /// Google screens. Returns an error message, or null on success or when
  /// nothing needed doing.
  static Future<String?> run(AppState s, {bool force = false}) async {
    if (_running) return force ? 'A backup is already running. Try again in a moment.' : null;
    final p = await SharedPreferences.getInstance();
    final now = DateTime.now();
    if (!force) {
      final f = await freq();
      if (!isDue(f, await lastBackup(), now)) return null;
      final t = DateTime.tryParse(p.getString(_kTry) ?? '');
      if (t != null && now.difference(t) < retryAfter) return null;
    }
    _running = true;
    try {
      final net = await ScreenSecure.networkType();
      if (net == 'none') return force ? 'No internet connection.' : null;
      if (await wifiOnly() && net == 'mobile') {
        return force
            ? 'Wi-Fi only is on. Connect to Wi-Fi, or allow mobile data on this screen.'
            : null;
      }
      await p.setString(_kTry, now.toUtc().toIso8601String());
      try {
        await DriveBackup()
            .backUp(jsonEncode(await BackupService.fullSnapshot(s)), silent: !force);
        await p.setString(_kLast, DateTime.now().toUtc().toIso8601String());
        await p.setString(_kErr, '');
        return null;
      } on DriveException catch (e) {
        await p.setString(_kErr, e.message);
        return e.message;
      } catch (_) {
        const m = 'Backup failed. It will try again later.';
        await p.setString(_kErr, m);
        return m;
      }
    } finally {
      _running = false;
    }
  }
}
