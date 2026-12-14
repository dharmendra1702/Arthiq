import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;

import '../config.dart';

/// Google Drive backup, like WhatsApp: the backup lives in a hidden folder of
/// your own Google Drive that only Arthiq can open (the `drive.appdata`
/// scope). It is never sent to us. The newest [keep] backups are kept.
///
/// Needs a Google Cloud OAuth client for the app (package name + the SHA-1 of
/// your signing key). Without it, sign-in fails and [DriveException] says so.
/// See README, "Google Drive backup".
class DriveBackup {
  static const _scope = 'https://www.googleapis.com/auth/drive.appdata';
  static const filePrefix = 'Arthiq backup';
  static const keep = 3;
  static bool _ready = false;

  final http.Client _client;
  DriveBackup({http.Client? client}) : _client = client ?? http.Client();

  Future<Map<String, String>> _headers({bool silent = false}) async {
    try {
      if (!_ready) {
        await GoogleSignIn.instance.initialize(
            serverClientId:
                kGoogleServerClientId.isEmpty ? null : kGoogleServerClientId);
        _ready = true;
      }
      if (silent) {
        // Automatic backup never opens a Google screen: it uses the earlier sign-in only.
        final pending = GoogleSignIn.instance.attemptLightweightAuthentication();
        final known = pending == null ? null : await pending;
        if (known == null) {
          throw const DriveException(
              'Google sign-in is needed again. Open Google Drive backup and tap Back up now.');
        }
        final saved = await known.authorizationClient.authorizationForScopes([_scope]);
        if (saved == null) {
          throw const DriveException(
              'Google needs your permission again. Open Google Drive backup and tap Back up now.');
        }
        return {'Authorization': 'Bearer ${saved.accessToken}'};
      }
      // Manual: reuse the earlier sign-in first, so Google's account screen only shows when needed.
      try {
        final pending = GoogleSignIn.instance.attemptLightweightAuthentication();
        final known = pending == null ? null : await pending;
        if (known != null) {
          final saved = await known.authorizationClient.authorizationForScopes([_scope]);
          if (saved != null) return {'Authorization': 'Bearer ${saved.accessToken}'};
        }
      } catch (_) {
        // fall through to the full sign-in below
      }
      final account = await GoogleSignIn.instance.authenticate();
      final authz = await account.authorizationClient.authorizeScopes([_scope]);
      return {'Authorization': 'Bearer ${authz.accessToken}'};
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const DriveException('Sign-in was cancelled.');
      }
      if (e.code.name == 'clientConfigurationError' ||
          e.code.name == 'providerConfigurationError') {
        throw const DriveException(
            'Google Drive is not set up in this build yet. The Google sign-in settings are missing or do not match the signing key.');
      }
      throw DriveException('Google sign-in is not available (${e.code.name}).');
    } catch (e) {
      if (e is DriveException) rethrow;
      throw const DriveException('Could not sign in to Google. Try again.');
    }
  }

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run().timeout(const Duration(seconds: 90));
    } on DriveException {
      rethrow;
    } on TimeoutException {
      throw const DriveException(
          'Google Drive took too long to answer. Check your connection and try again.');
    } catch (_) {
      throw const DriveException(
          'Could not reach Google Drive. Check your connection and try again.');
    }
  }

  Never _fail(http.Response r) {
    String why = 'HTTP ${r.statusCode}';
    try {
      why = ((jsonDecode(r.body) as Map)['error'] as Map)['message'] as String;
    } catch (_) {}
    throw DriveException('Google Drive said: $why');
  }

  Future<List<DriveFile>> _list(Map<String, String> h) async {
    final r = await _client.get(
      Uri.https('www.googleapis.com', '/drive/v3/files', {
        'spaces': 'appDataFolder',
        'q': "name contains '$filePrefix' and trashed = false",
        'orderBy': 'modifiedTime desc',
        'pageSize': '30',
        'fields': 'files(id,name,modifiedTime,size)',
      }),
      headers: h,
    );
    if (r.statusCode != 200) _fail(r);
    final files = (jsonDecode(r.body) as Map)['files'] as List;
    return [
      for (final f in files.cast<Map>())
        DriveFile(
          f['id'] as String,
          DateTime.tryParse(f['modifiedTime'] as String? ?? ''),
          int.tryParse('${f['size']}') ?? 0,
        ),
    ];
  }

  static String _stamp(DateTime d) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${d.year}-${two(d.month)}-${two(d.day)} ${two(d.hour)}${two(d.minute)}';
  }

  /// Uploads [backupJson] as a new dated file, then removes backups beyond the newest [keep].
  /// [silent] is for automatic backup: it never shows a Google screen.
  Future<DriveFile> backUp(String backupJson, {bool silent = false}) =>
      _guard(() => _backUp(backupJson, silent));

  Future<DriveFile> _backUp(String backupJson, bool silent) async {
    final h = await _headers(silent: silent);
    const boundary = 'arthiq_boundary_4c1e';
    final meta = jsonEncode({
      'name': '$filePrefix ${_stamp(DateTime.now())}.json',
      'mimeType': 'application/json',
      'parents': ['appDataFolder'],
    });
    final body = '--$boundary\r\nContent-Type: application/json; charset=UTF-8\r\n\r\n$meta\r\n'
        '--$boundary\r\nContent-Type: application/json\r\n\r\n$backupJson\r\n--$boundary--';
    final req = http.Request(
        'POST',
        Uri.https('www.googleapis.com', '/upload/drive/v3/files',
            {'uploadType': 'multipart', 'fields': 'id,modifiedTime,size'}))
      ..headers.addAll(h)
      ..headers['Content-Type'] = 'multipart/related; boundary=$boundary'
      ..bodyBytes = utf8.encode(body);
    final r = await http.Response.fromStream(await _client.send(req));
    if (r.statusCode != 200) _fail(r);
    final f = jsonDecode(r.body) as Map;
    final made = DriveFile(
      f['id'] as String,
      DateTime.tryParse(f['modifiedTime'] as String? ?? ''),
      int.tryParse('${f['size']}') ?? 0,
    );
    await _prune(h, made);
    return made;
  }

  /// Deletes backups older than the newest [keep]. A failure here never fails
  /// the backup itself. Skipped when the new backup is far smaller than an older
  /// one, so a wiped phone cannot push the last good backups out.
  Future<void> _prune(Map<String, String> h, DriveFile made) async {
    try {
      final all = await _list(h);
      var biggestOld = 0;
      for (final f in all) {
        if (f.id != made.id && f.size > biggestOld) biggestOld = f.size;
      }
      if (made.size > 0 && made.size < biggestOld * 0.3) return;
      for (final old in all.skip(keep)) {
        await _client.delete(
            Uri.https('www.googleapis.com', '/drive/v3/files/${old.id}'),
            headers: h);
      }
    } catch (_) {}
  }

  /// Downloads the latest backup, or throws if there is none.
  Future<(DriveFile, Uint8List)> fetchLatest() => _guard(_fetchLatest);

  Future<(DriveFile, Uint8List)> _fetchLatest() async {
    final h = await _headers();
    final all = await _list(h);
    if (all.isEmpty) {
      throw const DriveException('No Arthiq backup was found in this Google account.');
    }
    final f = all.first;
    final r = await _client.get(
        Uri.https('www.googleapis.com', '/drive/v3/files/${f.id}', {'alt': 'media'}),
        headers: h);
    if (r.statusCode != 200) _fail(r);
    return (f, r.bodyBytes);
  }
}

class DriveFile {
  final String id;
  final DateTime? modified;
  final int size;
  const DriveFile(this.id, this.modified, this.size);
}

class DriveException implements Exception {
  final String message;
  const DriveException(this.message);
  @override
  String toString() => message;
}
