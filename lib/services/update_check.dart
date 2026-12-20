import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'cloud.dart';
import 'screen_secure.dart';

/// The newest release you published from the admin console.
class ReleaseInfo {
  ReleaseInfo({
    required this.version,
    required this.notes,
    required this.url,
    required this.sha256,
    required this.url32,
    required this.sha25632,
  });
  final String version;
  final String notes;
  final String url; // 64-bit phones (almost all)
  final String sha256;
  final String url32; // optional, for very old 32-bit phones
  final String sha25632;

  /// Reads the reply of the `latest_release` function. Null when none is published.
  static ReleaseInfo? parse(Object? json) {
    var j = json;
    if (j is List && j.isNotEmpty) j = j.first;
    if (j is! Map) return null;
    final map = j;
    String f(String k) => '${map[k] ?? ''}'.trim();
    final v = f('version');
    if (v.isEmpty) return null;
    return ReleaseInfo(
      version: v,
      notes: f('notes'),
      url: f('url'),
      sha256: f('sha256').toLowerCase(),
      url32: f('url32'),
      sha25632: f('sha256_32').toLowerCase(),
    );
  }
}

/// Compares "1.2.10" style versions. Returns <0, 0 or >0.
int compareVersions(String a, String b) {
  List<int> parts(String v) => v
      .split('+')
      .first
      .split('.')
      .map((p) => int.tryParse(p.trim()) ?? 0)
      .toList();
  final x = parts(a), y = parts(b);
  for (var i = 0; i < 3; i++) {
    final p = i < x.length ? x[i] : 0;
    final q = i < y.length ? y[i] : 0;
    if (p != q) return p.compareTo(q);
  }
  return 0;
}

/// Only http(s) links from the server are ever opened.
String? safeHttps(Object? v) {
  final s = (v ?? '').toString().trim();
  final u = Uri.tryParse(s);
  return (u != null && u.scheme == 'https' && u.host.isNotEmpty) ? s : null;
}

/// A newer release found when the app opened, ready to offer.
class PendingUpdate {
  PendingUpdate(this.release, this.file, this.current);
  final ReleaseInfo release;
  final (String url, String sha) file;
  final String current;
}

/// Quietly looks for a newer Arthiq when the app opens. A version the person
/// has said "Later" to is not offered again; the next version is.
class UpdatePrompt {
  static const _skipKey = 'update_skipped';

  static Future<PendingUpdate?> find() async {
    if (!Updater.configured) return null;
    try {
      final info = await PackageInfo.fromPlatform();
      final r = await Updater.latest().timeout(const Duration(seconds: 8));
      if (r == null || compareVersions(r.version, info.version) <= 0) return null;
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getString(_skipKey) == r.version) return null;
      final f = await Updater.fileFor(r);
      if (f == null) return null;
      return PendingUpdate(r, f, info.version);
    } catch (_) {
      return null;
    }
  }

  static Future<void> skip(String version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_skipKey, version);
    } catch (_) {}
  }
}

/// Checks for a newer Arthiq and downloads it. Sends nothing about the person.
class Updater {
  /// Newest published release, or null when none is published.
  static Future<ReleaseInfo?> latest() async {
    final r = await Cloud.rpc('latest_release', const {});
    return ReleaseInfo.parse(r);
  }

  /// Picks the right file for this phone, or null if the release has none.
  static Future<(String url, String sha)?> fileFor(ReleaseInfo r) async {
    final abi = (await ScreenSecure.deviceInfo())['abi'] ?? '';
    final old32 = abi.startsWith('armeabi') || abi == 'x86';
    if (old32 && r.url32.isNotEmpty) return (r.url32, r.sha25632);
    if (r.url.isNotEmpty && !old32) return (r.url, r.sha256);
    if (r.url.isNotEmpty) return (r.url, r.sha256);
    return null;
  }

  /// Downloads [url] to the app's cache folder and checks its SHA-256 when
  /// [sha] is given. Returns the file path. [onProgress] gets 0.0 to 1.0.
  static Future<String> download(
    String url,
    String sha,
    void Function(double) onProgress,
  ) async {
    if (!Cloud.isOwnFile(url)) throw const HttpException('untrusted link');
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = 'Arthiq';
    final file = File('${Directory.systemTemp.path}/arthiq-update.apk');
    try {
      if (await file.exists()) await file.delete();
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close().timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) throw HttpException('status ${res.statusCode}');
      final total = res.contentLength;
      const cap = 150 * 1024 * 1024;
      var got = 0;
      final out = file.openWrite();
      try {
        await for (final chunk in res.timeout(const Duration(seconds: 30))) {
          got += chunk.length;
          if (got > cap) throw const FormatException('too large');
          out.add(chunk);
          if (total > 0) onProgress(got / total);
        }
      } finally {
        await out.close();
      }
      if (got < 1024 * 100) throw const FormatException('too small');
      if (sha.isNotEmpty) {
        final digest = (await sha256.bind(file.openRead()).first).toString();
        if (digest != sha) {
          await file.delete();
          throw const FormatException('checksum');
        }
      }
      onProgress(1);
      return file.path;
    } catch (_) {
      try {
        if (await file.exists()) await file.delete();
      } catch (_) {}
      rethrow;
    } finally {
      client.close(force: true);
    }
  }

  static bool get configured => kCloudOn;
}
