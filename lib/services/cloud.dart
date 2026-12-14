import 'dart:convert';
import 'dart:io';

import '../config.dart';

/// Tiny client for your Supabase project. It only ever calls two public
/// database functions: `record_install` and `latest_release`.
class Cloud {
  static String get _base => kSupabaseUrl.endsWith('/')
      ? kSupabaseUrl.substring(0, kSupabaseUrl.length - 1)
      : kSupabaseUrl;

  static HttpClient _client() => HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..userAgent = 'Arthiq';

  /// Calls the database function [fn] with [args]. Returns the decoded reply,
  /// or throws if the server says no.
  static Future<dynamic> rpc(String fn, Map<String, Object?> args) async {
    if (!kCloudOn) throw const HttpException('not set up');
    final c = _client();
    try {
      final req = await c.postUrl(Uri.parse('$_base/rest/v1/rpc/$fn'));
      req.headers.contentType = ContentType.json;
      req.headers.set('apikey', kSupabaseKey);
      // New style publishable keys are not JWTs and go in `apikey` only.
      if (!kSupabaseKey.startsWith('sb_')) {
        req.headers.set('Authorization', 'Bearer $kSupabaseKey');
      }
      req.add(utf8.encode(jsonEncode(args)));
      final res = await req.close().timeout(const Duration(seconds: 10));
      final text = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 10));
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw HttpException('status ${res.statusCode}');
      }
      if (text.length > 200000) throw const FormatException('too large');
      return text.isEmpty ? null : jsonDecode(text);
    } finally {
      c.close(force: true);
    }
  }

  /// Only downloads from your own Supabase project are trusted.
  static bool isOwnFile(String url) {
    final u = Uri.tryParse(url);
    final own = Uri.tryParse(_base);
    return u != null &&
        own != null &&
        u.scheme == 'https' &&
        u.host == own.host &&
        u.path.startsWith('/storage/v1/object/public/');
  }
}
