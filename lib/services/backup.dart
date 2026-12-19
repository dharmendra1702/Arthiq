import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pointycastle/export.dart' as pc;

import '../state/app_state.dart';
import 'vault.dart';

class BackupException implements Exception {
  final String message;
  const BackupException(this.message);
  @override
  String toString() => message;
}

/// Export + encrypted backup. Encrypted files use:
///   magic(6) | salt(16) | iv(16) | hmac-sha256(32) | AES-256-CBC ciphertext
/// Keys come from PBKDF2-HMAC-SHA256 (100k rounds): 32 bytes AES + 32 bytes MAC.
class BackupService {
  /// Internal file-format id; kept so backups made by older builds still open.
  static final _magic = utf8.encode('AURUM1');
  static const _saltLen = 16;
  static const _ivLen = 16;
  static const _macLen = 32;
  static const _rounds = 100000;

  static String _stamp() => DateFormat('yyyy-MM-dd').format(DateTime.now());

  static Future<File> _write(String name, List<int> bytes) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/$name');
    await f.writeAsBytes(bytes, flush: true);
    return f;
  }

  // ───────────── plain exports ─────────────

  static Future<File> exportCsv(AppState s) {
    // Quote every text cell, and defuse spreadsheet formulas (=, +, -, @).
    String esc(String v) {
      final safe = RegExp(r'^[=+\-@\t\r]').hasMatch(v) ? "'$v" : v;
      return '"${safe.replaceAll('"', '""')}"';
    }
    final rows = StringBuffer('Date,Type,Amount,Account,To Account,Category,Note\n');
    final chrono = [...s.txs]..sort((a, b) => a.date.compareTo(b.date));
    for (final t in chrono) {
      rows.writeln([
        DateFormat('yyyy-MM-dd HH:mm').format(t.dateTime),
        t.type.name,
        t.amount.toString(),
        esc(s.acc(t.accountId)?.name ?? ''),
        esc(s.acc(t.toAccountId)?.name ?? ''),
        esc(s.cat(t.categoryId)?.name ?? ''),
        esc(t.note),
      ].join(','));
    }
    return _write('arthiq-transactions-${_stamp()}.csv', utf8.encode(rows.toString()));
  }

  static Future<File> exportJson(AppState s) => _write(
        'arthiq-data-${_stamp()}.json',
        utf8.encode(const JsonEncoder.withIndent('  ').convert(s.snapshot())),
      );

  // ───────────── what a backup holds ─────────────

  /// The data plus the private vault, for backups that keep it safe: the
  /// encrypted file and Google Drive. The vault travels as the same encrypted
  /// file it is on this phone, so it still needs the vault PIN to open.
  /// CSV and JSON exports are plain text and never get this.
  static Future<Map<String, dynamic>> fullSnapshot(AppState s) async {
    final data = s.snapshot();
    final vault = await VaultService.exportBytes();
    if (vault != null) data['vault'] = base64Encode(vault);
    return data;
  }

  // ───────────── encrypted backup ─────────────

  static Uint8List _rand(int n) {
    final r = Random.secure();
    return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
  }

  static Uint8List _derive(String pass, Uint8List salt) {
    final d = pc.PBKDF2KeyDerivator(pc.HMac(pc.SHA256Digest(), 64))
      ..init(pc.Pbkdf2Parameters(salt, _rounds, 64));
    return d.process(Uint8List.fromList(utf8.encode(pass)));
  }

  static bool isEncrypted(Uint8List bytes) {
    if (bytes.length < _magic.length) return false;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return false;
    }
    return true;
  }

  static Future<File> encryptedBackup(AppState s, String pass) async {
    final salt = _rand(_saltLen);
    final ivBytes = _rand(_ivLen);
    final keys = await Isolate.run(() => _derive(pass, salt));

    final encrypter = enc.Encrypter(
      enc.AES(enc.Key(Uint8List.fromList(keys.sublist(0, 32))),
          mode: enc.AESMode.cbc),
    );
    final cipher = encrypter
        .encryptBytes(utf8.encode(jsonEncode(await fullSnapshot(s))),
            iv: enc.IV(ivBytes))
        .bytes;

    final mac = Hmac(sha256, keys.sublist(32))
        .convert([...salt, ...ivBytes, ...cipher])
        .bytes;

    final out = BytesBuilder()
      ..add(_magic)
      ..add(salt)
      ..add(ivBytes)
      ..add(mac)
      ..add(cipher);
    return _write('arthiq-backup-${_stamp()}.arthiq', out.toBytes());
  }

  static bool _safeEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  // ───────────── restore ─────────────

  /// Restores the data. Returns the encrypted vault file when the backup
  /// holds one: the caller then asks for its PIN (see offerVaultRestore).
  static Future<Uint8List?> restore(
      AppState s, Uint8List bytes, String? pass) async {
    Map<String, dynamic> data;
    try {
      if (isEncrypted(bytes)) {
        if (pass == null || pass.isEmpty) {
          throw const BackupException('A passphrase is required.');
        }
        var o = _magic.length;
        final salt = Uint8List.fromList(bytes.sublist(o, o += _saltLen));
        final iv = Uint8List.fromList(bytes.sublist(o, o += _ivLen));
        final mac = bytes.sublist(o, o += _macLen);
        final cipher = Uint8List.fromList(bytes.sublist(o));

        final keys = await Isolate.run(() => _derive(pass, salt));
        final expected = Hmac(sha256, keys.sublist(32))
            .convert([...salt, ...iv, ...cipher]).bytes;
        if (!_safeEqual(mac, expected)) {
          throw const BackupException(
              'Wrong passphrase, or the file is damaged.');
        }
        final plain = enc.Encrypter(
          enc.AES(enc.Key(Uint8List.fromList(keys.sublist(0, 32))),
              mode: enc.AESMode.cbc),
        ).decryptBytes(enc.Encrypted(cipher), iv: enc.IV(iv));
        data = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
      } else {
        data = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      }
    } on BackupException {
      rethrow;
    } catch (_) {
      throw const BackupException('That file could not be read as an Arthiq backup.');
    }
    try {
      await s.restore(data);
    } on FormatException catch (e) {
      throw BackupException(e.message);
    } catch (_) {
      throw const BackupException('The backup is incomplete or from an incompatible version.');
    }
    final v = data['vault'];
    if (v is String && v.isNotEmpty) {
      try {
        return base64Decode(v);
      } catch (_) {}
    }
    return null;
  }
}
