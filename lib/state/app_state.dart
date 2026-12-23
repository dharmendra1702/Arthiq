import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import '../config.dart';
import '../l10n/strings.dart';
import '../services/csv_import.dart';
import '../services/prices.dart';
import '../services/auto_backup.dart';
import '../services/stats_ping.dart';
import '../services/screen_secure.dart';
import '../theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/db.dart';
import '../models/models.dart';
import '../services/sms_parser.dart';
import '../services/widget_sync.dart';
import '../services/sms_reader.dart';
import '../utils/format.dart';

class MonthPoint {
  final DateTime month;
  final double income;
  final double expense;
  const MonthPoint(this.month, this.income, this.expense);
}

class AppState extends ChangeNotifier {
  final AppDb _db = AppDb();
  late SharedPreferences _prefs;

  bool ready = false;
  List<Account> accounts = [];
  List<Category> categories = [];
  List<TxItem> txs = [];
  List<Budget> budgets = [];
  List<Goal> goals = [];
  List<Recurring> recurring = [];
  List<Loan> loans = [];
  List<LoanRecord> loanRecords = [];
  List<GoalLog> goalLogs = [];
  List<PendingTx> pending = [];
  List<Asset> assets = [];

  /// Merchant (lower-case) -> category id, learned from the user's choices.
  Map<String, int> rules = {};

  String currency = '₹';
  String userName = '';
  bool hideBalance = false;
  ThemeMode themeMode = ThemeMode.system;
  AppPalette palette = AppPalette.graphite;
  int startDay = 1; // day of month a budget period starts (1-28)
  bool hideIncome = false;
  bool onboarded = true;
  bool widgetAmounts = false; // show amounts on the home-screen widget
  String language = 'en';
  Map<String, double> rates = {}; // currency symbol -> value of 1 unit in main currency

  // SMS tracking: 'unset' (not chosen yet) | 'manual' | 'sms'
  String trackMode = 'unset';
  bool appLock = false;
  int lockSecs = 0; // 0 = lock as soon as the app is left
  bool smsAuto = false; // add confident matches without asking
  int smsCursor = 0; // newest message already looked at (epoch millis)
  int lastScanAt = 0;
  int lastScanFound = 0;
  bool scanning = false;

  bool get smsOn => trackMode == 'sms';

  // ───────────────────────── lifecycle ─────────────────────────

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    // People who already had Arthiq before onboarding existed skip it.
    onboarded = _prefs.getBool('onboarded') ?? _prefs.containsKey('seeded');
    try {
      final raw = _prefs.getString('rates');
      if (raw != null) {
        rates = {
          for (final e in (jsonDecode(raw) as Map).entries)
            e.key as String: (e.value as num).toDouble(),
        };
      }
    } catch (_) {}
    currency = _prefs.getString('currency') ?? '₹';
    userName = _prefs.getString('name') ?? '';
    hideBalance = _prefs.getBool('hide') ?? false;
    themeMode = ThemeMode
        .values[_prefs.getInt('theme') ?? ThemeMode.system.index];
    palette = AppPalette.values[
        (_prefs.getInt('palette') ?? AppPalette.graphite.index)
            .clamp(0, AppPalette.values.length - 1)];
    trackMode = _prefs.getString('trackMode') ?? 'unset';
    if (!kSmsEnabled && trackMode != 'manual') {
      trackMode = 'manual'; // this build has no SMS reading
      await _prefs.setString('trackMode', 'manual');
    }
    smsAuto = _prefs.getBool('smsAuto') ?? false;
    appLock = _prefs.getBool('lock') ?? false;
    startDay = (_prefs.getInt('startDay') ?? 1).clamp(1, 28);
    widgetAmounts = _prefs.getBool('widgetAmounts') ?? false;
    language = _prefs.getString('lang') ?? 'en';
    if (!L10n.names.containsKey(language)) language = 'en';
    L10n.code = language;
    hideIncome = _prefs.getBool('hideIncome') ?? false;
    lockSecs = _prefs.getInt('lockSecs') ?? 0;
    userAge = _prefs.getInt('age');
    confirmDelete = _prefs.getBool('confirmDelete') ?? true;
    smsCursor = _prefs.getInt('smsCursor') ?? 0;
    lastScanAt = _prefs.getInt('lastScanAt') ?? 0;
    lastScanFound = _prefs.getInt('lastScanFound') ?? 0;
    if (!(_prefs.getBool('seeded') ?? false)) {
      await _seed();
      await _prefs.setBool('seeded', true);
    }
    await _load();
    await runRecurring();
    ready = true;
    _syncWidget();
    notifyListeners();
    unawaited(scanSms());
    unawaited(AutoBackup.run(this));
    _reportInstall();
  }

  Future<void> _seed() async {
    const expense = <List<Object>>[
      ['Food & Dining', 'food', 0xFFE07A5F],
      ['Groceries', 'groceries', 0xFF81B29A],
      ['Transport', 'transport', 0xFF6C9BD2],
      ['Fuel', 'fuel', 0xFFE9A23B],
      ['Shopping', 'shopping', 0xFFD98BB0],
      ['Bills', 'bills', 0xFF5BC0BE],
      ['Rent', 'rent', 0xFF9B8AE0],
      ['Health', 'health', 0xFFEF6F7B],
      ['Entertainment', 'entertainment', 0xFFF2CC8F],
      ['Travel', 'travel', 0xFF7FB7BE],
      ['Education', 'education', 0xFFB5C99A],
      ['Subscriptions', 'subscriptions', 0xFFC08497],
      ['Gifts', 'gifts', 0xFFD4AF37],
      ['Other', 'other', 0xFF8E8A80],
    ];
    // One list for everything: an entry is just income or spending by the
    // type of the transaction it is used on, not by its category.
    const income = <List<Object>>[
      ['Salary', 'salary', 0xFF58D6A1],
      ['Freelance', 'freelance', 0xFF5BC0BE],
      ['Investments', 'investment', 0xFFD4AF37],
      ['Interest', 'interest', 0xFF81B29A],
    ];
    for (final e in [...expense, ...income]) {
      await _db.insert(
        'categories',
        Category(
                name: e[0] as String,
                icon: e[1] as String,
                color: e[2] as int,
                isIncome: false)
            .toMap(),
      );
    }
    await _db.insert(
      'accounts',
      const Account(name: 'Cash', kind: 'cash', initial: 0, color: 0xFFD4AF37)
          .toMap(),
    );
  }

  /// Older installs kept separate income and spending categories, so names
  /// like "Gifts" and "Other" exist twice. Fold each pair into the first one
  /// and repoint everything that used the duplicate.
  Future<void> _mergeDuplicateCategories() async {
    final rows = await _db.all('categories');
    final keep = <String, int>{};
    for (final r in rows) {
      final id = r['id'] as int;
      final key = (r['name'] as String).trim().toLowerCase();
      final first = keep[key];
      if (first == null) {
        keep[key] = id;
        continue;
      }
      for (final t in const [
        'transactions',
        'budgets',
        'recurring',
        'pending',
        'merchant_rules'
      ]) {
        await _db.exec(
            'UPDATE $t SET category_id = ? WHERE category_id = ?', [first, id]);
      }
      await _db.delete('categories', id);
    }
  }

  Future<void> _load() async {
    await _mergeDuplicateCategories();
    accounts = _sorted((await _db.all('accounts')).map(Account.fromMap).toList(),
        'accOrder', (a) => a.id);
    categories = _sorted(
        (await _db.all('categories')).map(Category.fromMap).toList(),
        'catOrder',
        (c) => c.id);
    txs = (await _db.all('transactions')).map(TxItem.fromMap).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    budgets = (await _db.all('budgets')).map(Budget.fromMap).toList();
    goals = (await _db.all('goals')).map(Goal.fromMap).toList();
    recurring = (await _db.all('recurring')).map(Recurring.fromMap).toList();
    loans = (await _db.all('loans')).map(Loan.fromMap).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    loanRecords =
        (await _db.all('loan_records')).map(LoanRecord.fromMap).toList();
    goalLogs = (await _db.all('goal_log')).map(GoalLog.fromMap).toList();
    pending = (await _db.all('pending')).map(PendingTx.fromMap).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    assets = (await _db.all('assets')).map(Asset.fromMap).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    rules = {
      for (final r in await _db.all('merchant_rules'))
        r['merchant'] as String: r['category_id'] as int,
    };
  }

  Future<void> _reload() async {
    await _load();
    notifyListeners();
    _syncWidget();
  }

  // ───────────────────────── widget, order, language ─────────────────────────

  /// Pushes the widget text. Amounts stay hidden unless the person opts in,
  /// because a widget is visible without unlocking the app.
  void _syncWidget() {
    final now = DateTime.now();
    final month = DateTime(now.year, now.month);
    final show = widgetAmounts && !hideBalance;
    WidgetSync.push(
      amount: show ? Fmt.money(total(TxType.expense, month), currency) : 'Arthiq',
      sub: show
          ? trf('spent this month · {} total', [Fmt.money(totalBalance, currency)])
          : tr('Tap to add a transaction'),
      accent: palette.tokens(true).gold.toARGB32(),
    );
    _syncExtraWidgets(show, month);
  }

  bool get _isDark =>
      themeMode == ThemeMode.dark ||
      (themeMode == ThemeMode.system &&
          WidgetsBinding.instance.platformDispatcher.platformBrightness ==
              Brightness.dark);

  /// Quick add and Budget progress widgets. Quick add never shows a number.
  /// Budget progress shows only names and percentages unless the person
  /// allowed amounts; the private vault is never part of either.
  void _syncExtraWidgets(bool show, DateTime month) {
    final t = palette.tokens(_isDark);
    WidgetSync.pushQuick(
      title: tr('Add to Arthiq'),
      expense: tr('Expense'),
      income: tr('Income'),
      transfer: tr('Transfer'),
      bg: t.surface.toARGB32(),
      fg: t.text.toARGB32(),
      muted: t.muted.toARGB32(),
      accent: t.gold.toARGB32(),
      expenseColor: Pal.expense.toARGB32(),
      incomeColor: Pal.income.toARGB32(),
    );

    final rows = <({double ratio, Map<String, Object> row})>[];
    for (final b in budgets) {
      final spent = spentFor(b, month);
      final ratio = b.cap <= 0 ? 0.0 : spent / b.cap;
      final cat = b.categoryId == null
          ? null
          : categories.where((c) => c.id == b.categoryId).firstOrNull;
      final name = b.categoryId == null
          ? tr('Overall budget')
          : tr(cat?.name ?? 'Category');
      final color = ratio > 1
          ? Pal.expense
          : (ratio >= 0.8 ? const Color(0xFFE5A23C) : t.gold);
      rows.add((
        ratio: ratio,
        row: {
          'name': name,
          'sub': show
              ? '${Fmt.money(spent, currency, compact: true)} / ${Fmt.money(b.cap, currency, compact: true)}'
              : Fmt.percent(ratio),
          'pct': ratio.clamp(0.0, 1.0).toDouble(),
          'color': color.toARGB32(),
        },
      ));
    }
    rows.sort((a, b) => b.ratio.compareTo(a.ratio));
    WidgetSync.pushBudgets(
      title: tr('Budgets'),
      month: Fmt.monthShort(month),
      empty: tr('No budgets yet. Add one from More, then Budgets.'),
      rows: jsonEncode([for (final r in rows.take(4)) r.row]),
      bg: t.surface.toARGB32(),
      fg: t.text.toARGB32(),
      muted: t.muted.toARGB32(),
      track: t.surface2.toARGB32(),
    );
  }

  Future<void> setWidgetAmounts(bool v) async {
    widgetAmounts = v;
    await _prefs.setBool('widgetAmounts', v);
    notifyListeners();
    _syncWidget();
  }

  Future<void> setLanguage(String code) async {
    if (!L10n.names.containsKey(code)) return;
    language = code;
    L10n.code = code;
    await _prefs.setString('lang', code);
    notifyListeners();
    _syncWidget();
  }

  List<int> _order(String key) {
    try {
      return (jsonDecode(_prefs.getString(key) ?? '[]') as List).cast<int>();
    } catch (_) {
      return [];
    }
  }

  List<T> _sorted<T>(List<T> l, String key, int? Function(T) id) {
    final order = _order(key);
    final rank = {for (var i = 0; i < order.length; i++) order[i]: i};
    final out = [...l];
    out.sort((a, b) {
      final c = (rank[id(a)] ?? 1 << 30).compareTo(rank[id(b)] ?? 1 << 30);
      return c != 0 ? c : (id(a) ?? 0).compareTo(id(b) ?? 0);
    });
    return out;
  }

  Future<void> reorderAccounts(int oldI, int newI) async {
    if (newI > oldI) newI--;
    final a = accounts.removeAt(oldI);
    accounts.insert(newI, a);
    await _prefs.setString('accOrder', jsonEncode([for (final x in accounts) x.id]));
    notifyListeners();
  }

  Future<void> reorderCategories(int oldI, int newI) async {
    if (newI > oldI) newI--;
    final c = categories.removeAt(oldI);
    categories.insert(newI, c);
    await _prefs.setString('catOrder', jsonEncode([for (final x in categories) x.id]));
    notifyListeners();
  }

  // ───────────────────────── lookups ─────────────────────────

  Account? acc(int? id) => accounts.where((a) => a.id == id).firstOrNull;
  Category? cat(int? id) => categories.where((c) => c.id == id).firstOrNull;

  /// The single category list, used for expenses and income alike.
  List<Category> get categoryList => List.of(categories);

  String money(double v, {bool compact = false, bool mask = true}) {
    if (hideBalance && mask) return '$currency ••••';
    return Fmt.money(v, currency, compact: compact);
  }

  // ───────────────────────── calculations ─────────────────────────

  static bool sameMonth(int ms, DateTime m) {
    final d = DateTime.fromMillisecondsSinceEpoch(ms);
    return d.year == m.year && d.month == m.month;
  }

  double balanceOf(Account a) {
    var b = a.initial;
    for (final t in txs) {
      switch (t.type) {
        case TxType.income:
          if (t.accountId == a.id) b += t.amount;
        case TxType.expense:
          if (t.accountId == a.id) b -= t.amount;
        case TxType.transfer:
          if (t.accountId == a.id) b -= t.amount;
          if (t.toAccountId == a.id) b += t.amount;
        case TxType.adjust:
          if (t.accountId == a.id) b += t.amount;
      }
    }
    return b;
  }

  /// Sets an account to the balance the bank shows. The gap is stored as an
  /// Adjustment entry, so history stays honest and reports are not touched.
  Future<bool> adjustBalance(Account a, double target) async {
    final diff = target - balanceOf(a);
    if (diff.abs() < 0.005) return false;
    await addTx(TxItem(
      type: TxType.adjust,
      amount: double.parse(diff.toStringAsFixed(2)),
      accountId: a.id!,
      note: 'Balance adjustment',
      date: DateTime.now().millisecondsSinceEpoch,
    ));
    return true;
  }

  /// Last Monday-to-Friday day of [m]'s month (public holidays are not known).
  static DateTime lastWorkingDay(DateTime m) {
    var d = DateTime(m.year, m.month + 1, 0);
    while (d.weekday == DateTime.saturday || d.weekday == DateTime.sunday) {
      d = d.subtract(const Duration(days: 1));
    }
    return d;
  }

  /// Savings are only meaningful once pay day has passed: earlier in the month
  /// income has not arrived yet and "saved" would look negative.
  bool savingsReady(DateTime m) {
    final now = DateTime.now();
    final cur = DateTime(now.year, now.month);
    final mm = DateTime(m.year, m.month);
    if (mm.isBefore(cur)) return true;
    if (mm.isAfter(cur)) return false;
    final last = lastWorkingDay(m);
    return !DateTime(now.year, now.month, now.day)
        .isBefore(DateTime(last.year, last.month, last.day));
  }

  double get totalBalance => accounts
      .where((a) => a.inBalance)
      .fold(0.0, (sum, a) => sum + toBase(balanceOf(a), a.currency));

  /// Converts [v] from a foreign currency symbol into the main currency.
  double toBase(double v, String? cur) {
    if (cur == null || cur.isEmpty || cur == currency) return v;
    return v * (rates[cur] ?? 1);
  }

  double _amt(TxItem t) => toBase(t.amount, acc(t.accountId)?.currency);

  /// Formats [v] in an account's own currency.
  String moneyIn(double v, String? cur, {bool compact = false}) {
    if (hideBalance) return '${(cur == null || cur.isEmpty) ? currency : cur}••••';
    return Fmt.money(v, (cur == null || cur.isEmpty) ? currency : cur,
        compact: compact);
  }

  /// Currencies used by accounts that differ from the main one.
  List<String> get foreignCurrencies => {
        for (final a in accounts)
          if (a.currency != null &&
              a.currency!.isNotEmpty &&
              a.currency != currency)
            a.currency!,
      }.toList();

  /// Fills in today's exchange rates for every other currency you use.
  /// Returns how many were updated (0 if offline).
  Future<int> fetchLiveRates() async {
    final live = await PriceService.ratesFor(foreignCurrencies, currency);
    for (final e in live.entries) {
      rates[e.key] = double.parse(e.value.toStringAsFixed(4));
    }
    if (live.isNotEmpty) {
      await _prefs.setString('rates', jsonEncode(rates));
      await _prefs.setInt('ratesAt', DateTime.now().millisecondsSinceEpoch);
      notifyListeners();
    }
    return live.length;
  }

  DateTime? get ratesUpdatedAt {
    final v = _prefs.getInt('ratesAt');
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }

  Future<void> setRate(String cur, double v) async {
    rates[cur] = v;
    await _prefs.setString('rates', jsonEncode(rates));
    notifyListeners();
  }

  /// A "month" runs from [startDay] to the day before [startDay] next month.
  DateTime periodStart(DateTime m) => DateTime(m.year, m.month, startDay);
  DateTime periodEnd(DateTime m) => DateTime(m.year, m.month + 1, startDay);

  bool inPeriod(int ms, DateTime m) =>
      ms >= periodStart(m).millisecondsSinceEpoch &&
      ms < periodEnd(m).millisecondsSinceEpoch;

  List<TxItem> inMonth(DateTime m) =>
      txs.where((t) => inPeriod(t.date, m)).toList();

  double total(TxType type, DateTime month) {
    var sum = 0.0;
    for (final t in txs) {
      if (!inPeriod(t.date, month)) continue;
      // Transfers and balance adjustments only move money between accounts or
      // correct a balance: they are never income or spending.
      if (t.type == type) sum += _amt(t);
    }
    return sum;
  }

  /// Expense totals keyed by category id (-1 = uncategorised).
  Map<int, double> spentByCategory(DateTime month) {
    final out = <int, double>{};
    for (final t in txs) {
      if (t.type != TxType.expense || !inPeriod(t.date, month)) continue;
      final k = t.categoryId ?? -1;
      out[k] = (out[k] ?? 0) + _amt(t);
    }
    return out;
  }

  List<double> dailySpend(DateTime month) {
    final start = periodStart(month);
    final days = periodEnd(month).difference(start).inDays;
    final out = List<double>.filled(days, 0);
    for (final t in txs) {
      if (t.type != TxType.expense || !inPeriod(t.date, month)) continue;
      final i = t.dateTime.difference(start).inDays;
      out[i.clamp(0, days - 1)] += _amt(t);
    }
    return out;
  }

  List<MonthPoint> monthly(int n) {
    final now = DateTime.now();
    return [
      for (var i = n - 1; i >= 0; i--)
        () {
          final m = DateTime(now.year, now.month - i);
          return MonthPoint(
              m, total(TxType.income, m), total(TxType.expense, m));
        }(),
    ];
  }

  double spentFor(Budget b, DateTime month) {
    final by = spentByCategory(month);
    if (b.categoryId == null) return by.values.fold(0.0, (s, v) => s + v);
    return by[b.categoryId] ?? 0;
  }

  static DateTime nextDate(DateTime d, String every) {
    switch (every) {
      case 'daily':
        return DateTime(d.year, d.month, d.day + 1, d.hour, d.minute);
      case 'weekly':
        return DateTime(d.year, d.month, d.day + 7, d.hour, d.minute);
      default:
        final y = d.month == 12 ? d.year + 1 : d.year;
        final m = d.month == 12 ? 1 : d.month + 1;
        final last = DateUtils.getDaysInMonth(y, m);
        return DateTime(y, m, d.day > last ? last : d.day, d.hour, d.minute);
    }
  }

  // ───────────────────────── transactions ─────────────────────────

  Future<void> addTx(TxItem t) async {
    await _db.insert('transactions', t.toMap());
    await _reload();
  }

  Future<void> updateTx(TxItem t) async {
    await _db.update('transactions', t.toMap());
    await _reload();
  }

  /// Removes from memory first so a Dismissible leaves the tree immediately.
  Future<TxItem> deleteTx(TxItem t) async {
    txs.removeWhere((x) => x.id == t.id);
    notifyListeners();
    await _db.delete('transactions', t.id!);
    return t;
  }

  Future<void> restoreTx(TxItem t) async {
    await _db.insert('transactions', t.toMap());
    await _reload();
  }

  // ───────────────────────── accounts / categories ─────────────────────────

  Future<void> saveAccount(Account a) async {
    if (a.id == null) {
      await _db.insert('accounts', a.toMap());
    } else {
      await _db.update('accounts', a.toMap());
    }
    await _reload();
  }

  Future<void> deleteAccount(int id) async {
    await _db.deleteWhere(
        'transactions', 'account_id = ? OR to_account_id = ?', [id, id]);
    await _db.deleteWhere(
        'recurring', 'account_id = ? OR to_account_id = ?', [id, id]);
    await _db.detachPendingAccount(id);
    await _db.delete('accounts', id);
    await _reload();
  }

  Future<int> saveCategory(Category c) async {
    final id = await _db.insert('categories', c.toMap());
    await _reload();
    return id;
  }

  Future<void> deleteCategory(int id) async {
    await _db.exec('UPDATE transactions SET category_id = NULL WHERE category_id = ?', [id]);
    await _db.exec('UPDATE recurring SET category_id = NULL WHERE category_id = ?', [id]);
    await _db.exec('UPDATE pending SET category_id = NULL WHERE category_id = ?', [id]);
    await _db.deleteWhere('budgets', 'category_id = ?', [id]);
    await _db.deleteWhere('merchant_rules', 'category_id = ?', [id]);
    await _db.delete('categories', id);
    await _reload();
  }

  // ───────────────────────── CSV import ─────────────────────────

  /// Imports an Arthiq-style CSV (Date, Type, Amount, Account, To Account,
  /// Category, Note). Unknown accounts and categories are created. Returns
  /// how many rows were added; rows already present are skipped.
  Future<int> importCsv(String text) async {
    final rows = CsvImport.parse(text, defaultCurrency: currency);
    final accByName = {for (final a in accounts) a.name.toLowerCase(): a};
    final catByKey = {
      for (final c in categories) c.name.toLowerCase(): c,
    };
    final seen = {
      for (final t in txs)
        '${t.date ~/ 60000}|${t.amount}|${t.accountId}|${t.note}',
    };
    var added = 0;
    var swatch = accounts.length;
    Future<Account> account(String name) async {
      final key = name.toLowerCase();
      final have = accByName[key];
      if (have != null) return have;
      final id = await _db.insert(
          'accounts',
          Account(
            name: name,
            kind: 'bank',
            initial: 0,
            color: Pal.swatches[swatch++ % Pal.swatches.length],
          ).toMap());
      final made = Account(
          id: id,
          name: name,
          kind: 'bank',
          initial: 0,
          color: Pal.swatches[(swatch - 1) % Pal.swatches.length]);
      accByName[key] = made;
      return made;
    }

    Future<int?> category(String name) async {
      if (name.isEmpty) return null;
      final key = name.toLowerCase();
      final have = catByKey[key];
      if (have != null) return have.id;
      final c = Category(
          name: name,
          icon: 'other',
          color: Pal.swatches[catByKey.length % Pal.swatches.length],
          isIncome: false);
      final id = await _db.insert('categories', c.toMap());
      catByKey[key] = Category(
          id: id, name: name, icon: 'other', color: c.color, isIncome: false);
      return id;
    }

    for (final r in rows) {
      final a = await account(r.account.isEmpty ? 'Imported' : r.account);
      final to = r.type == TxType.transfer && r.toAccount.isNotEmpty
          ? await account(r.toAccount)
          : null;
      final tx = TxItem(
        type: r.type,
        amount: r.amount,
        accountId: a.id!,
        toAccountId: to?.id,
        categoryId: (r.type == TxType.transfer || r.type == TxType.adjust)
            ? null
            : await category(r.category),
        note: r.note,
        date: r.date.millisecondsSinceEpoch,
      );
      final key = '${tx.date ~/ 60000}|${tx.amount}|${tx.accountId}|${tx.note}';
      if (seen.contains(key)) continue; // already in Arthiq before this import
      await _db.insert('transactions', tx.toMap());
      added++;
    }
    await _reload();
    return added;
  }

  // ───────────────────────── budgets / goals / recurring ─────────────────────────

  Future<void> saveBudget(Budget b) async {
    // One budget per category (or one overall).
    final existing =
        budgets.where((x) => x.categoryId == b.categoryId).firstOrNull;
    final row = Budget(id: existing?.id, categoryId: b.categoryId, cap: b.cap);
    if (existing == null) {
      await _db.insert('budgets', row.toMap());
    } else {
      await _db.update('budgets', row.toMap());
    }
    await _reload();
  }

  Future<void> deleteBudget(int id) async {
    await _db.delete('budgets', id);
    await _reload();
  }

  Future<void> saveGoal(Goal g) async {
    if (g.id == null) {
      await _db.insert('goals', g.toMap());
    } else {
      await _db.update('goals', g.toMap());
    }
    await _reload();
  }

  Future<void> deleteGoal(int id) async {
    await _db.deleteWhere('goal_log', 'goal_id = ?', [id]);
    await _db.delete('goals', id);
    await _reload();
  }

  Goal? goalById(int id) {
    for (final g in goals) {
      if (g.id == id) return g;
    }
    return null;
  }

  /// Newest first.
  List<GoalLog> logsOf(Goal g) =>
      goalLogs.where((l) => l.goalId == g.id).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  /// Puts money into a goal (positive) or takes it out (negative) and keeps a
  /// line in the goal's history. A withdrawal never goes below zero.
  Future<void> contribute(Goal g, double amount, {String note = ''}) async {
    final next = (g.saved + amount).clamp(0.0, double.infinity).toDouble();
    final moved = next - g.saved;
    if (moved == 0 || g.id == null) return;
    await _db.update('goals', g.copyWith(saved: next).toMap());
    await _db.insert(
        'goal_log',
        GoalLog(
                goalId: g.id!,
                amount: moved,
                date: DateTime.now().millisecondsSinceEpoch,
                note: note)
            .toMap());
    await _reload();
  }

  Future<void> addRecurring(Recurring r) async {
    await _db.insert('recurring', r.toMap());
    await _load();
    await runRecurring();
  }

  /// Saves changes to a planned payment you edited.
  Future<void> saveRecurring(Recurring r) async {
    await _db.update('recurring', r.toMap());
    await _load();
    await runRecurring();
  }

  /// Planned payments that ask first and are now due.
  List<Recurring> get duePlanned {
    final now = DateTime.now().millisecondsSinceEpoch;
    return recurring.where((r) => !r.auto && r.next <= now).toList()
      ..sort((a, b) => a.next.compareTo(b.next));
  }

  Future<void> payPlanned(Recurring r) async {
    await _db.insert(
      'transactions',
      TxItem(
        type: r.type,
        amount: r.amount,
        accountId: r.accountId,
        toAccountId: r.toAccountId,
        categoryId: r.categoryId,
        note: r.note,
        date: DateTime.now().millisecondsSinceEpoch,
      ).toMap(),
    );
    await _advancePlanned(r);
  }

  Future<void> skipPlanned(Recurring r) => _advancePlanned(r);

  Future<void> _advancePlanned(Recurring r) async {
    if (r.every == 'once') {
      await _db.delete('recurring', r.id!);
    } else {
      final now = DateTime.now();
      var n = DateTime.fromMillisecondsSinceEpoch(r.next);
      var g = 0;
      do {
        n = nextDate(n, r.every);
        g++;
      } while (!n.isAfter(now) && g < 400);
      await _db.update(
          'recurring', r.copyWith(next: n.millisecondsSinceEpoch).toMap());
    }
    await _reload();
  }

  Future<void> deleteRecurring(int id) async {
    await _db.delete('recurring', id);
    await _reload();
  }

  /// Posts every recurring transaction that has come due.
  Future<void> runRecurring() async {
    final now = DateTime.now();
    var changed = false;
    for (final r in List<Recurring>.from(recurring)) {
      if (!r.auto) continue; // waits for Pay / Skip
      var next = DateTime.fromMillisecondsSinceEpoch(r.next);
      var guard = 0;
      var moved = false;
      while (!next.isAfter(now) && guard < 400) {
        await _db.insert(
          'transactions',
          TxItem(
            type: r.type,
            amount: r.amount,
            accountId: r.accountId,
            toAccountId: r.toAccountId,
            categoryId: r.categoryId,
            note: r.note,
            date: next.millisecondsSinceEpoch,
          ).toMap(),
        );
        if (r.every == 'once') {
          await _db.delete('recurring', r.id!);
          changed = true;
          break;
        }
        next = nextDate(next, r.every);
        guard++;
        moved = true;
      }
      if (moved) {
        await _db.update(
            'recurring', r.copyWith(next: next.millisecondsSinceEpoch).toMap());
        changed = true;
      }
    }
    if (changed) await _load();
    notifyListeners();
  }

  // ───────────────────────── settings ─────────────────────────

  Future<void> setCurrency(String c) async {
    currency = c;
    await _prefs.setString('currency', c);
    notifyListeners();
  }

  Future<void> setName(String n) async {
    userName = n.trim();
    await _prefs.setString('name', userName);
    notifyListeners();
  }

  Future<void> setHide(bool v) async {
    hideBalance = v;
    await _prefs.setBool('hide', v);
    notifyListeners();
    _syncWidget();
  }

  Future<void> setAppLock(bool v) async {
    appLock = v;
    await _prefs.setBool('lock', v);
    await ScreenSecure.set(v);
    notifyListeners();
  }

  Future<void> setLockSecs(int v) async {
    lockSecs = v;
    await _prefs.setInt('lockSecs', v);
    notifyListeners();
  }

  Future<void> setOnboarded() async {
    onboarded = true;
    await _prefs.setBool('onboarded', true);
    notifyListeners();
    _reportInstall();
  }

  Future<void> setStartDay(int v) async {
    startDay = v.clamp(1, 28);
    await _prefs.setInt('startDay', startDay);
    notifyListeners();
  }

  Future<void> setHideIncome(bool v) async {
    hideIncome = v;
    await _prefs.setBool('hideIncome', v);
    notifyListeners();
  }

  /// Income amounts follow "Hide income" as well as "Hide balances".
  String incomeMoney(double v, {bool compact = false}) =>
      hideIncome ? '$currency ••••' : money(v, compact: compact);

  // ───────────────────────── loans ─────────────────────────

  double loanPaid(Loan l) => loanRecords
      .where((r) => r.loanId == l.id)
      .fold(0.0, (sum, r) => sum + r.amount);

  double loanRemaining(Loan l) =>
      (l.total - loanPaid(l)).clamp(0.0, double.infinity);

  List<LoanRecord> recordsOf(Loan l) =>
      loanRecords.where((r) => r.loanId == l.id).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  /// Total still owed to you, and total you still owe.
  double get owedToMe => loans
      .where((l) => l.lent)
      .fold(0.0, (sum, l) => sum + loanRemaining(l));
  double get iOwe => loans
      .where((l) => !l.lent)
      .fold(0.0, (sum, l) => sum + loanRemaining(l));

  Future<void> saveLoan(Loan l) async {
    if (l.id == null) {
      await _db.insert('loans', l.toMap());
    } else {
      await _db.update('loans', l.toMap());
    }
    await _reload();
  }

  Future<void> deleteLoan(int id) async {
    await _db.deleteWhere('loan_records', 'loan_id = ?', [id]);
    await _db.delete('loans', id);
    await _reload();
  }

  Future<void> addLoanRecord(LoanRecord r) async {
    await _db.insert('loan_records', r.toMap());
    await _reload();
  }

  Future<void> deleteLoanRecord(int id) async {
    await _db.delete('loan_records', id);
    await _reload();
  }

  // ───────────────────────── assets & net worth ─────────────────────────

  double get assetsValue => assets.fold(0.0, (a, x) => a + x.value);
  double get assetsInvested => assets.fold(0.0, (a, x) => a + x.invested);

  /// Accounts + assets + money lent out - money borrowed.
  double get netWorth => totalBalance + assetsValue + owedToMe - iOwe;

  Future<void> saveAsset(Asset a) async {
    if (a.id == null) {
      await _db.insert('assets', a.toMap());
    } else {
      await _db.update('assets', a.toMap());
    }
    await _reload();
  }

  Future<void> deleteAsset(int id) async {
    await _db.delete('assets', id);
    await _reload();
  }

  /// Fetches latest prices for assets that have a symbol and a quantity.
  /// Returns how many were updated. Needs internet; manual values are never
  /// touched when a lookup fails.
  Future<int> refreshPrices() async {
    var updated = 0;
    for (final a in List<Asset>.from(assets)) {
      if (a.symbol.trim().isEmpty || a.quantity <= 0) continue;
      final price = await PriceService.quote(a.symbol.trim(), currency);
      if (price == null) continue;
      await _db.update(
          'assets',
          Asset(
            id: a.id,
            name: a.name,
            kind: a.kind,
            invested: a.invested,
            value: price * a.quantity,
            quantity: a.quantity,
            symbol: a.symbol,
            color: a.color,
            date: a.date,
            updated: DateTime.now().millisecondsSinceEpoch,
            note: a.note,
          ).toMap());
      updated++;
    }
    if (updated > 0) await _reload();
    return updated;
  }

  // ───────────────────────── reason history ─────────────────────────

  /// Notes you have used before for this kind of entry, most used first.
  /// [typed] narrows the list as you type.
  List<ReasonHint> reasonHints(TxType type,
      {int? categoryId, String typed = '', int limit = 8}) {
    final q = typed.trim().toLowerCase();
    final seen = <String, List<Object>>{}; // key -> [note, amount, count, last]
    for (final t in txs) {
      if (t.type != type) continue;
      if (type != TxType.transfer &&
          categoryId != null &&
          t.categoryId != categoryId) {
        continue;
      }
      final n = t.note.trim();
      if (n.isEmpty) continue;
      final k = n.toLowerCase();
      if (q.isNotEmpty && !k.contains(q)) continue;
      final e = seen[k];
      if (e == null) {
        // txs are newest first, so the first one seen carries the latest amount.
        seen[k] = [n, t.amount, 1, t.date];
      } else {
        e[2] = (e[2] as int) + 1;
      }
    }
    final list = seen.values.toList()
      ..sort((a, b) {
        final c = (b[2] as int).compareTo(a[2] as int);
        return c != 0 ? c : (b[3] as int).compareTo(a[3] as int);
      });
    return [
      for (final e in list.take(limit))
        ReasonHint(e[0] as String, e[1] as double, e[2] as int),
    ];
  }

  // ───────────────────────── anonymous usage count ─────────────────────────

  int? userAge;

  /// Installs and updates only. See StatsPing for exactly what is sent.
  void _reportInstall() {
    if (!onboarded) return;
    unawaited(StatsPing.report(name: userName, age: userAge));
  }

  Future<void> setAge(int? v) async {
    userAge = (v != null && v >= 1 && v <= 120) ? v : null;
    if (userAge == null) {
      await _prefs.remove('age');
    } else {
      await _prefs.setInt('age', userAge!);
    }
    notifyListeners();
  }

  bool confirmDelete = true; // ask before deleting

  Future<void> setConfirmDelete(bool v) async {
    confirmDelete = v;
    await _prefs.setBool('confirmDelete', v);
    notifyListeners();
  }

  Future<void> setPalette(AppPalette p) async {
    palette = p;
    await _prefs.setInt('palette', p.index);
    notifyListeners();
    _syncWidget();
  }

  Future<void> setTheme(ThemeMode m) async {
    themeMode = m;
    await _prefs.setInt('theme', m.index);
    notifyListeners();
    _syncWidget();
  }

  // ───────────────────────── SMS tracking ─────────────────────────

  Future<void> setTrackMode(String mode) async {
    trackMode = mode;
    await _prefs.setString('trackMode', mode);
    notifyListeners();
  }

  Future<void> setSmsAuto(bool v) async {
    smsAuto = v;
    await _prefs.setBool('smsAuto', v);
    notifyListeners();
  }

  /// Switches SMS tracking on (permission must already be granted).
  /// [lookbackDays] of 0 means "only messages that arrive from now on".
  /// Returns how many transactions were detected.
  Future<int> enableSms({required int lookbackDays}) async {
    smsCursor = DateTime.now()
        .subtract(Duration(days: lookbackDays))
        .millisecondsSinceEpoch;
    await _prefs.setInt('smsCursor', smsCursor);
    await setTrackMode('sms');
    return scanSms();
  }

  Account? _matchAccount(String? last4) {
    if (last4 != null) {
      final hit = accounts.where((a) => a.hint == last4).firstOrNull;
      if (hit != null) return hit;
    }
    return accounts.length == 1 ? accounts.first : null;
  }

  int? _categoryFor(ParsedSms p) {
    final learned = rules[p.merchant.toLowerCase()];
    if (learned != null && cat(learned) != null) return learned;
    Category? pick(String name) => categories
        .where((c) => c.name == name)
        .firstOrNull;
    return (pick(p.categoryHint) ?? pick('Other'))?.id;
  }

  /// Reads new bank/UPI messages, parses them on-device and either adds them
  /// (auto mode, confident match) or queues them for review.
  Future<int> scanSms() async {
    if (!smsOn || scanning || !SmsReader.supported) return 0;
    if (!await SmsReader.hasPermission()) return 0;
    scanning = true;
    notifyListeners();
    var added = 0;
    try {
      final msgs = await SmsReader.readInbox(since: smsCursor);
      msgs.sort((a, b) => a.date.compareTo(b.date));
      final seen = await _db.seenHashes();
      final fresh = <String>[];
      var newest = smsCursor;

      for (final m in msgs) {
        final ms = m.date.millisecondsSinceEpoch;
        if (ms > newest) newest = ms;
        final p = SmsParser.parse(sender: m.sender, body: m.body, date: m.date);
        if (p == null || seen.contains(p.hash)) continue;

        final acc = _matchAccount(p.last4);
        final catId = _categoryFor(p);
        if (smsAuto && p.confident && acc != null) {
          await _db.insert(
            'transactions',
            TxItem(
              type: p.isIncome ? TxType.income : TxType.expense,
              amount: p.amount,
              accountId: acc.id!,
              categoryId: catId,
              note: p.merchant,
              date: ms,
              fromSms: true,
            ).toMap(),
          );
        } else {
          await _db.insert(
            'pending',
            PendingTx(
              isIncome: p.isIncome,
              amount: p.amount,
              merchant: p.merchant,
              accountId: acc?.id,
              categoryId: catId,
              last4: p.last4,
              bank: p.bank,
              date: ms,
              hash: p.hash,
            ).toMap(),
          );
        }
        fresh.add(p.hash);
        added++;
      }

      await _db.markSeen(fresh);
      smsCursor = newest;
      lastScanAt = DateTime.now().millisecondsSinceEpoch;
      lastScanFound = added;
      await _prefs.setInt('smsCursor', smsCursor);
      await _prefs.setInt('lastScanAt', lastScanAt);
      await _prefs.setInt('lastScanFound', lastScanFound);
      await _load();
    } finally {
      scanning = false;
      notifyListeners();
    }
    return added;
  }

  Future<void> acceptPending(PendingTx p) async {
    if (accounts.isEmpty) return;
    // Never trust a stored account id: it may belong to a deleted account.
    final valid = acc(p.accountId) != null;
    final tx = p.toTx(valid ? p.accountId! : accounts.first.id!);
    await _db.insert('transactions', tx.toMap());
    await finishPending(p, tx);
  }

  /// Adds every pending item whose account is known; the rest need a choice.
  Future<void> acceptAllPending() async {
    for (final p in List<PendingTx>.from(pending)) {
      if (p.accountId == null && accounts.length > 1) continue;
      await acceptPending(p);
    }
  }

  /// Call after a pending item has become a real transaction [tx].
  /// Learns the merchant's category and the account's last-4 digits.
  Future<void> finishPending(PendingTx p, TxItem tx) async {
    if (p.id != null) await _db.delete('pending', p.id!);
    if (tx.categoryId != null && tx.type != TxType.transfer) {
      await _db.insert('merchant_rules', {
        'merchant': p.merchant.toLowerCase(),
        'category_id': tx.categoryId,
      });
    }
    final a = acc(tx.accountId);
    if (a != null && p.last4 != null && (a.hint == null || a.hint!.isEmpty)) {
      await _db.update('accounts', a.withHint(p.last4).toMap());
    }
    await _reload();
  }

  Future<void> ignorePending(PendingTx p) async {
    if (p.id != null) await _db.delete('pending', p.id!);
    await _reload();
  }

  Future<void> ignoreAllPending() async {
    await _db.clearTable('pending');
    await _reload();
  }

  Future<void> resetLearning() async {
    await _db.clearTable('merchant_rules');
    await _reload();
  }

  // ───────────────────────── backup / restore ─────────────────────────

  Map<String, dynamic> snapshot() => {
        'app': 'arthiq',
        'version': 1,
        'exported': DateTime.now().toIso8601String(),
        'settings': {'currency': currency, 'name': userName},
        'accounts': accounts.map((e) => e.toMap()).toList(),
        'categories': categories.map((e) => e.toMap()).toList(),
        'transactions': txs.map((e) => e.toMap()).toList(),
        'budgets': budgets.map((e) => e.toMap()).toList(),
        'goals': goals.map((e) => e.toMap()).toList(),
        'recurring': recurring.map((e) => e.toMap()).toList(),
        'loans': loans.map((e) => e.toMap()).toList(),
        'loan_records': loanRecords.map((e) => e.toMap()).toList(),
        'goal_log': goalLogs.map((e) => e.toMap()).toList(),
        'assets': assets.map((e) => e.toMap()).toList(),
        'merchant_rules': [
          for (final e in rules.entries)
            {'merchant': e.key, 'category_id': e.value},
        ],
      };

  Future<void> restore(Map<String, dynamic> data) async {
    if (data['app'] != 'arthiq' && data['app'] != 'aurum') {
      throw const FormatException('This is not an Arthiq backup.');
    }
    final rows = <String, List<Map<String, Object?>>>{
      for (final t in AppDb.tables)
        t: ((data[t] as List?) ?? const [])
            .map((e) => Map<String, Object?>.from(e as Map))
            .toList(),
    };
    await _db.replaceAll(rows);
    // Detections refer to the old accounts and categories; drop them.
    await _db.clearTable('pending');
    final s = data['settings'];
    if (s is Map) {
      currency = (s['currency'] as String?) ?? currency;
      userName = (s['name'] as String?) ?? userName;
      await _prefs.setString('currency', currency);
      await _prefs.setString('name', userName);
    }
    await _prefs.setBool('seeded', true);
    await _reload();
  }

  Future<void> eraseAll() async {
    await _db.replaceAll({});
    await _db.clearTable('pending');
    await _seed();
    await _prefs.setBool('seeded', true);
    await _reload();
  }
}
