import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:pointycastle/export.dart' as pc;
import 'package:sqflite/sqflite.dart' show getDatabasesPath;

import 'screen_secure.dart';

/// One private account inside the vault.
class VaultAccount {
  VaultAccount(this.id, this.name, this.color, this.initial);
  final int id;
  String name;
  int color;
  double initial;

  Map<String, Object?> toJson() =>
      {'id': id, 'name': name, 'color': color, 'initial': initial};
  factory VaultAccount.fromJson(Map<String, dynamic> j) => VaultAccount(
      j['id'] as int,
      j['name'] as String,
      j['color'] as int,
      (j['initial'] as num).toDouble());
}

/// One private transaction. type: 0 expense, 1 income, 2 transfer.
class VaultTx {
  VaultTx({
    required this.id,
    required this.type,
    required this.amount,
    required this.acc,
    this.to,
    this.cat = '',
    this.note = '',
    required this.date,
  });
  final int id;
  int type;
  double amount;
  int acc;
  int? to;
  String cat;
  String note;
  int date;

  Map<String, Object?> toJson() => {
        'id': id,
        't': type,
        'a': amount,
        'acc': acc,
        'to': to,
        'cat': cat,
        'n': note,
        'd': date,
      };
  factory VaultTx.fromJson(Map<String, dynamic> j) => VaultTx(
        id: j['id'] as int,
        type: j['t'] as int,
        amount: (j['a'] as num).toDouble(),
        acc: j['acc'] as int,
        to: j['to'] as int?,
        cat: (j['cat'] as String?) ?? '',
        note: (j['n'] as String?) ?? '',
        date: j['d'] as int,
      );
}

class VaultData {
  VaultData({
    required this.accounts,
    required this.cats,
    required this.txs,
    required this.nextId,
    this.lockSecs = 0,
  });
  List<VaultAccount> accounts;
  List<String> cats;
  List<VaultTx> txs;
  int nextId;

  /// 0 = lock the moment you leave, otherwise seconds of grace.
  int lockSecs;

  static const defaultCats = [
    'General',
    'Food',
    'Travel',
    'Gifts',
    'Health',
    'Shopping',
    'Other',
  ];

  factory VaultData.fresh() => VaultData(
        accounts: [VaultAccount(1, 'Private', 0xFF0A6B52, 0)],
        cats: List.of(defaultCats),
        txs: [],
        nextId: 2,
      );

  Map<String, Object?> toJson() => {
        'v': 1,
        'accounts': accounts.map((e) => e.toJson()).toList(),
        'cats': cats,
        'txs': txs.map((e) => e.toJson()).toList(),
        'nextId': nextId,
        'lockSecs': lockSecs,
      };

  factory VaultData.fromJson(Map<String, dynamic> j) => VaultData(
        accounts: [
          for (final e in j['accounts'] as List)
            VaultAccount.fromJson((e as Map).cast<String, dynamic>())
        ],
        cats: [for (final e in j['cats'] as List) e as String],
        txs: [
          for (final e in j['txs'] as List)
            VaultTx.fromJson((e as Map).cast<String, dynamic>())
        ]..sort((a, b) => b.date.compareTo(a.date)),
        nextId: j['nextId'] as int,
        lockSecs: (j['lockSecs'] as int?) ?? 0,
      );

  double balanceOf(int accId) {
    var b = accounts.firstWhere((a) => a.id == accId).initial;
    for (final t in txs) {
      if (t.type == 1 && t.acc == accId) b += t.amount;
      if (t.type == 0 && t.acc == accId) b -= t.amount;
      if (t.type == 2) {
        if (t.acc == accId) b -= t.amount;
        if (t.to == accId) b += t.amount;
      }
    }
    return b;
  }

  double get total => accounts.fold(0.0, (s, a) => s + balanceOf(a.id));
}

class VaultException implements Exception {
  const VaultException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// The private vault: its own encrypted file, separate from the main database.
///
/// Everything (accounts, transactions, settings, even the lock timeout) lives
/// inside one AES-256 encrypted file. The key comes from the vault PIN, so
/// without the PIN the contents cannot be read, and there is no recovery if it
/// is forgotten. Nothing about the vault is stored anywhere else, and the main
/// app never reads this file.
class VaultService {
  static final _magic = utf8.encode('ARTVLT1');
  static const _saltLen = 16;
  static const _ivLen = 16;
  static const _macLen = 32;
  static const _rounds = 200000;
  static const minPinLength = 6;
  static const maxPinLength = 10;

  static VaultData? data;
  static Uint8List? _keys;
  static Uint8List? _salt;

  static bool get unlocked => data != null && _keys != null;

  static Future<File> _file() async =>
      File('${await getDatabasesPath()}/sync_cache.bin');

  static Future<bool> exists() async => (await _file()).exists();

  // ───────────── crypto helpers ─────────────

  static Uint8List _rand(int n) {
    final r = Random.secure();
    return Uint8List.fromList(List<int>.generate(n, (_) => r.nextInt(256)));
  }

  static Uint8List _derive(String pin, Uint8List salt) {
    final d = pc.PBKDF2KeyDerivator(pc.HMac(pc.SHA256Digest(), 64))
      ..init(pc.Pbkdf2Parameters(salt, _rounds, 64));
    return d.process(Uint8List.fromList(utf8.encode(pin)));
  }

  /// Native PBKDF2 when available (about 0.2 s); otherwise the Dart version
  /// in a background isolate (several seconds on a slow phone). Same result.
  static Future<Uint8List> _deriveKeys(String pin, Uint8List salt) async {
    final fast = await ScreenSecure.pbkdf2(pin, salt, _rounds, 64);
    if (fast != null && fast.length == 64) return fast;
    return Isolate.run(() => _derive(pin, salt));
  }

  static bool _safeEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static Uint8List _seal(Map<String, Object?> json, Uint8List keys, Uint8List salt) {
    final iv = _rand(_ivLen);
    final cipher = enc.Encrypter(
      enc.AES(enc.Key(Uint8List.fromList(keys.sublist(0, 32))),
          mode: enc.AESMode.cbc),
    ).encryptBytes(utf8.encode(jsonEncode(json)), iv: enc.IV(iv)).bytes;
    final mac =
        Hmac(sha256, keys.sublist(32)).convert([...salt, ...iv, ...cipher]).bytes;
    return (BytesBuilder()
          ..add(_magic)
          ..add(salt)
          ..add(iv)
          ..add(mac)
          ..add(cipher))
        .toBytes();
  }

  /// Returns the decrypted JSON and the keys, or null when the PIN is wrong
  /// or the file is not a vault.
  static Future<({Map<String, dynamic> json, Uint8List keys, Uint8List salt})?>
      _open(Uint8List bytes, String pin) async {
    final head = _magic.length + _saltLen + _ivLen + _macLen;
    if (bytes.length <= head) return null;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return null;
    }
    var o = _magic.length;
    final salt = Uint8List.fromList(bytes.sublist(o, o += _saltLen));
    final iv = Uint8List.fromList(bytes.sublist(o, o += _ivLen));
    final mac = bytes.sublist(o, o += _macLen);
    final cipher = Uint8List.fromList(bytes.sublist(o));
    final keys = await _deriveKeys(pin, salt);
    final expected =
        Hmac(sha256, keys.sublist(32)).convert([...salt, ...iv, ...cipher]).bytes;
    if (!_safeEqual(mac, expected)) return null;
    try {
      final plain = enc.Encrypter(
        enc.AES(enc.Key(Uint8List.fromList(keys.sublist(0, 32))),
            mode: enc.AESMode.cbc),
      ).decryptBytes(enc.Encrypted(cipher), iv: enc.IV(iv));
      return (
        json: jsonDecode(utf8.decode(plain)) as Map<String, dynamic>,
        keys: keys,
        salt: salt,
      );
    } catch (_) {
      return null;
    }
  }

  /// Opens with keys that are already known (fingerprint unlock). No PIN and
  /// no slow key derivation.
  static Future<({Map<String, dynamic> json, Uint8List salt})?> _openWithKeys(
      Uint8List bytes, Uint8List keys) async {
    final head = _magic.length + _saltLen + _ivLen + _macLen;
    if (bytes.length <= head || keys.length != 64) return null;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return null;
    }
    var o = _magic.length;
    final salt = Uint8List.fromList(bytes.sublist(o, o += _saltLen));
    final iv = Uint8List.fromList(bytes.sublist(o, o += _ivLen));
    final mac = bytes.sublist(o, o += _macLen);
    final cipher = Uint8List.fromList(bytes.sublist(o));
    final expected =
        Hmac(sha256, keys.sublist(32)).convert([...salt, ...iv, ...cipher]).bytes;
    if (!_safeEqual(mac, expected)) return null;
    try {
      final plain = enc.Encrypter(
        enc.AES(enc.Key(Uint8List.fromList(keys.sublist(0, 32))),
            mode: enc.AESMode.cbc),
      ).decryptBytes(enc.Encrypted(cipher), iv: enc.IV(iv));
      return (json: jsonDecode(utf8.decode(plain)) as Map<String, dynamic>, salt: salt);
    } catch (_) {
      return null;
    }
  }

  // ───────────── fingerprint unlock ─────────────
  // The vault keys are sealed with a hardware-backed Android Keystore key and
  // kept in a small file next to the vault. Reading them needs the person to
  // pass the fingerprint check first (done by the screen). Turning it off, or
  // changing the PIN elsewhere, simply removes or replaces that file.

  static Future<File> _bioFile() async =>
      File('${await getDatabasesPath()}/sync_cache.bio');

  static Future<bool> bioEnabled() async => (await _bioFile()).exists();

  /// Call while unlocked, after the fingerprint was checked.
  static Future<bool> enableBio() async {
    final k = _keys;
    if (k == null) return false;
    final sealed = await ScreenSecure.keystoreSeal(k);
    if (sealed == null) return false;
    await (await _bioFile()).writeAsBytes(sealed, flush: true);
    return true;
  }

  static Future<void> disableBio() async {
    final f = await _bioFile();
    if (await f.exists()) await f.delete();
    await ScreenSecure.keystoreForget();
  }

  /// Call after the fingerprint was checked. True when the vault is open.
  static Future<bool> unlockWithBio() async {
    final bf = await _bioFile();
    final vf = await _file();
    if (!await bf.exists() || !await vf.exists()) return false;
    final keys = await ScreenSecure.keystoreOpen(await bf.readAsBytes());
    if (keys == null) return false;
    final r = await _openWithKeys(await vf.readAsBytes(), keys);
    if (r == null) return false;
    try {
      data = VaultData.fromJson(r.json);
    } catch (_) {
      return false;
    }
    _keys = keys;
    _salt = r.salt;
    return true;
  }

  // ───────────── lifecycle ─────────────

  static Future<void> create(String pin) async {
    final salt = _rand(_saltLen);
    final keys = await _deriveKeys(pin, salt);
    _salt = salt;
    _keys = keys;
    data = VaultData.fresh();
    await save();
  }

  /// True when the PIN is right; the vault is then open in memory.
  static Future<bool> unlock(String pin) async {
    final f = await _file();
    if (!await f.exists()) return false;
    final r = await _open(await f.readAsBytes(), pin);
    if (r == null) return false;
    try {
      data = VaultData.fromJson(r.json);
    } catch (_) {
      return false;
    }
    _keys = r.keys;
    _salt = r.salt;
    return true;
  }

  /// Checks a PIN without changing what is open (used before sensitive steps).
  static Future<bool> verify(String pin) async {
    final f = await _file();
    if (!await f.exists()) return false;
    return (await _open(await f.readAsBytes(), pin)) != null;
  }

  static void lock() {
    data = null;
    _keys = null;
    _salt = null;
  }

  static Future<void> save() async {
    final d = data, k = _keys, s = _salt;
    if (d == null || k == null || s == null) {
      throw const VaultException('The vault is locked.');
    }
    final f = await _file();
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsBytes(_seal(d.toJson(), k, s), flush: true);
    await tmp.rename(f.path); // never leaves a half-written vault behind
  }

  static Future<void> changePin(String pin) async {
    final salt = _rand(_saltLen);
    final keys = await _deriveKeys(pin, salt);
    _salt = salt;
    _keys = keys;
    await save();
    if (await bioEnabled()) await enableBio(); // keep fingerprint unlock working
  }

  static Future<void> erase() async {
    lock();
    await disableBio();
    final f = await _file();
    if (await f.exists()) await f.delete();
    final tmp = File('${f.path}.tmp');
    if (await tmp.exists()) await tmp.delete();
  }

  // ───────────── backup of the vault itself ─────────────

  /// The encrypted file as it is on disk. Safe to share: it needs the PIN.
  static Future<Uint8List?> exportBytes() async {
    final f = await _file();
    return await f.exists() ? await f.readAsBytes() : null;
  }

  /// Replaces the vault with a backup file. [pin] must open that backup, and
  /// it becomes the vault PIN.
  static Future<void> restoreBytes(Uint8List bytes, String pin) async {
    final r = await _open(bytes, pin);
    if (r == null) {
      throw const VaultException(
          'That file is not a vault backup, or the PIN is wrong.');
    }
    data = VaultData.fromJson(r.json);
    _keys = r.keys;
    _salt = r.salt;
    await save();
    if (await bioEnabled()) await enableBio();
  }

  // ───────────── editing helpers ─────────────

  static int newId() {
    final d = data!;
    return d.nextId++;
  }
}
