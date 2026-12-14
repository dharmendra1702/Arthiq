import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'cloud.dart';
import 'screen_secure.dart';

/// Tells your Arthiq admin site about an install or an update, and nothing else.
///
/// It runs when the app is first opened after setup ("install") and when it is
/// opened for the first time after a new version ("update"). It sends a random
/// install id, the app version, the Android version and phone model, the name
/// and age typed during setup, and an approximate city worked out from the
/// phone's internet address. The app never reads GPS. It never sends money,
/// accounts, notes, messages or anything from the private vault.
class StatsPing {
  static bool _busy = false;

  static Future<void> report({required String name, required int? age}) async {
    if (!kCloudOn || _busy) return;
    _busy = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final info = await PackageInfo.fromPlatform();
      final sent = prefs.getString('trackedVersion');
      if (sent == info.version) return; // already told the server about this version
      var id = prefs.getString('installId');
      if (id == null || id.length < 16) {
        final r = Random.secure();
        id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
        await prefs.setString('installId', id);
      }
      final dev = await ScreenSecure.deviceInfo();
      final place = await _place();
      await Cloud.rpc('record_install', {
        'p_device_id': id,
        'p_event': sent == null ? 'install' : 'update',
        'p_version': info.version,
        'p_os_version': dev['os'] ?? '',
        'p_device_model': dev['model'] ?? '',
        'p_name': name,
        'p_age': age,
        'p_city': place?.$1,
        'p_region': place?.$2,
        'p_country': place?.$3,
      });
      await prefs.setString('trackedVersion', info.version);
    } catch (_) {
      // Never bother the person if this fails; it retries on the next launch.
    } finally {
      _busy = false;
    }
  }

  /// Approximate (city, region, country) from the phone's internet address.
  /// Best effort: returns null if it cannot be worked out.
  static Future<(String, String, String)?> _place() async {
    final c = HttpClient()
      ..connectionTimeout = const Duration(seconds: 5)
      ..userAgent = 'Arthiq';
    try {
      final req = await c.getUrl(Uri.parse('https://ipwho.is/?fields=success,city,region,country'));
      final res = await req.close().timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final text = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 6));
      final j = jsonDecode(text);
      if (j is! Map || j['success'] == false) return null;
      String f(Object? v) => (v ?? '').toString().trim();
      final city = f(j['city']), region = f(j['region']), country = f(j['country']);
      if (city.isEmpty && country.isEmpty) return null;
      return (city, region, country);
    } catch (_) {
      return null;
    } finally {
      c.close(force: true);
    }
  }
}
