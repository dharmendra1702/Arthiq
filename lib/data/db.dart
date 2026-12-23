import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Thin SQLite wrapper. Everything stays on the device.
class AppDb {
  static const tables = [
    'accounts',
    'categories',
    'transactions',
    'budgets',
    'goals',
    'recurring',
    'merchant_rules',
    'loans',
    'loan_records',
    'assets',
    'goal_log',
  ];

  /// Tables added in version 2 (SMS tracking).
  static const _smsTables = [
    'CREATE TABLE pending(id INTEGER PRIMARY KEY AUTOINCREMENT, income INTEGER NOT NULL, amount REAL NOT NULL, merchant TEXT NOT NULL, account_id INTEGER, category_id INTEGER, last4 TEXT, bank TEXT, date INTEGER NOT NULL, hash TEXT NOT NULL UNIQUE)',
    'CREATE TABLE seen_sms(hash TEXT PRIMARY KEY)',
    'CREATE TABLE merchant_rules(merchant TEXT PRIMARY KEY, category_id INTEGER NOT NULL)',
  ];

  /// Tables added in version 3 (loans).
  static const _loanTables = [
    'CREATE TABLE loans(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, lent INTEGER NOT NULL, principal REAL NOT NULL, interest REAL NOT NULL DEFAULT 0, color INTEGER NOT NULL, date INTEGER NOT NULL, note TEXT)',
    'CREATE TABLE loan_records(id INTEGER PRIMARY KEY AUTOINCREMENT, loan_id INTEGER NOT NULL, amount REAL NOT NULL, date INTEGER NOT NULL, note TEXT)',
  ];

  /// Columns added in version 4.
  static const _v4 = [
    'ALTER TABLE accounts ADD COLUMN currency TEXT',
    'ALTER TABLE accounts ADD COLUMN in_balance INTEGER NOT NULL DEFAULT 1',
    'ALTER TABLE recurring ADD COLUMN auto INTEGER NOT NULL DEFAULT 1',
  ];

  /// Column added in version 7: planned transfers need a destination account.
  static const _v7 = [
    'ALTER TABLE recurring ADD COLUMN to_account_id INTEGER',
  ];

  /// Table added in version 5 (asset manager).
  static const _assetTables = [
    'CREATE TABLE assets(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, kind TEXT NOT NULL, invested REAL NOT NULL, value REAL NOT NULL, quantity REAL NOT NULL DEFAULT 0, symbol TEXT, color INTEGER NOT NULL, date INTEGER NOT NULL, updated INTEGER NOT NULL, note TEXT)',
  ];

  /// Table added in version 6 (history of what went into each goal jar).
  static const _goalLogTables = [
    'CREATE TABLE goal_log(id INTEGER PRIMARY KEY AUTOINCREMENT, goal_id INTEGER NOT NULL, amount REAL NOT NULL, date INTEGER NOT NULL, note TEXT)',
  ];

  static const _schema = [
    'CREATE TABLE accounts(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, kind TEXT NOT NULL, initial REAL NOT NULL, color INTEGER NOT NULL, hint TEXT, currency TEXT, in_balance INTEGER NOT NULL DEFAULT 1)',
    'CREATE TABLE categories(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, icon TEXT NOT NULL, color INTEGER NOT NULL, income INTEGER NOT NULL)',
    'CREATE TABLE transactions(id INTEGER PRIMARY KEY AUTOINCREMENT, type INTEGER NOT NULL, amount REAL NOT NULL, account_id INTEGER NOT NULL, to_account_id INTEGER, category_id INTEGER, note TEXT, date INTEGER NOT NULL, src INTEGER NOT NULL DEFAULT 0)',
    'CREATE INDEX idx_tx_date ON transactions(date)',
    'CREATE TABLE budgets(id INTEGER PRIMARY KEY AUTOINCREMENT, category_id INTEGER, cap REAL NOT NULL)',
    'CREATE TABLE goals(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, target REAL NOT NULL, saved REAL NOT NULL, color INTEGER NOT NULL)',
    'CREATE TABLE recurring(id INTEGER PRIMARY KEY AUTOINCREMENT, type INTEGER NOT NULL, amount REAL NOT NULL, account_id INTEGER NOT NULL, category_id INTEGER, note TEXT, every TEXT NOT NULL, next INTEGER NOT NULL, auto INTEGER NOT NULL DEFAULT 1, to_account_id INTEGER)',
    ..._smsTables,
    ..._loanTables,
    ..._assetTables,
    ..._goalLogTables,
  ];

  Database? _d;

  Future<Database> get _db async => _d ??= await _open();

  Future<Database> _open() async {
    final path = p.join(await getDatabasesPath(), 'arthiq.db');
    return openDatabase(
      path,
      version: 7,
      onCreate: (db, v) async {
        for (final sql in _schema) {
          await db.execute(sql);
        }
      },
      onUpgrade: (db, from, to) async {
        if (from < 2) {
          await db.execute('ALTER TABLE accounts ADD COLUMN hint TEXT');
          await db.execute(
              'ALTER TABLE transactions ADD COLUMN src INTEGER NOT NULL DEFAULT 0');
          for (final sql in _smsTables) {
            await db.execute(sql);
          }
        }
        if (from < 4) {
          for (final sql in _v4) {
            await db.execute(sql);
          }
        }
        if (from < 3) {
          for (final sql in _loanTables) {
            await db.execute(sql);
          }
        }
        if (from < 5) {
          for (final sql in _assetTables) {
            await db.execute(sql);
          }
        }
        if (from < 6) {
          for (final sql in _goalLogTables) {
            await db.execute(sql);
          }
        }
        if (from < 7) {
          for (final sql in _v7) {
            await db.execute(sql);
          }
        }
      },
    );
  }

  // ───────── SMS helpers ─────────

  Future<Set<String>> seenHashes() async {
    final rows = await (await _db).query('seen_sms');
    return {for (final r in rows) r['hash'] as String};
  }

  Future<void> markSeen(Iterable<String> hashes) async {
    final db = await _db;
    final batch = db.batch();
    for (final h in hashes) {
      batch.insert('seen_sms', {'hash': h},
          conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    await batch.commit(noResult: true);
  }

  Future<void> exec(String sql, [List<Object?> args = const []]) async {
    await (await _db).execute(sql, args);
  }

  Future<void> clearTable(String table) async {
    await (await _db).delete(table);
  }

  /// Detached pending items must not point at a deleted account.
  Future<void> detachPendingAccount(int accountId) async {
    await (await _db).update('pending', {'account_id': null},
        where: 'account_id = ?', whereArgs: [accountId]);
  }

  Future<List<Map<String, Object?>>> all(String table) async =>
      (await _db).query(table);

  Future<int> insert(String table, Map<String, Object?> row) async =>
      (await _db).insert(table, row,
          conflictAlgorithm: ConflictAlgorithm.replace);

  Future<void> update(String table, Map<String, Object?> row) async {
    await (await _db)
        .update(table, row, where: 'id = ?', whereArgs: [row['id']]);
  }

  Future<void> delete(String table, int id) async {
    await (await _db).delete(table, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteWhere(
      String table, String where, List<Object?> args) async {
    await (await _db).delete(table, where: where, whereArgs: args);
  }

  /// Replaces the whole database in one transaction (restore / erase).
  Future<void> replaceAll(Map<String, List<Map<String, Object?>>> data) async {
    final db = await _db;
    await db.transaction((txn) async {
      for (final t in tables.reversed) {
        await txn.delete(t);
      }
      for (final t in tables) {
        final rows = data[t] ?? const <Map<String, Object?>>[];
        for (final row in rows) {
          await txn.insert(t, row);
        }
      }
    });
  }
}
