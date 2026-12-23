import 'package:flutter/material.dart';

/// [adjust] is a balance correction: a signed amount that moves one account's
/// balance but is never counted as income or spending.
enum TxType { expense, income, transfer, adjust }

class Account {
  final int? id;
  final String name;
  final String kind; // cash | bank | card | wallet | savings
  final double initial;
  final int color;

  /// Last 4 digits of the account or card number, used to match SMS alerts.
  final String? hint;

  /// Currency symbol for this account; null means the app's main currency.
  final String? currency;

  /// Whether the balance counts towards the total net worth.
  final bool inBalance;

  const Account({
    this.id,
    required this.name,
    required this.kind,
    required this.initial,
    required this.color,
    this.hint,
    this.currency,
    this.inBalance = true,
  });

  Color get colorValue => Color(color);

  Account withHint(String? h) => Account(
        id: id,
        name: name,
        kind: kind,
        initial: initial,
        color: color,
        hint: h,
        currency: currency,
        inBalance: inBalance,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'kind': kind,
        'initial': initial,
        'color': color,
        'hint': hint,
        'currency': currency,
        'in_balance': inBalance ? 1 : 0,
      };

  factory Account.fromMap(Map<String, Object?> m) => Account(
        id: m['id'] as int?,
        name: m['name'] as String,
        kind: m['kind'] as String,
        initial: (m['initial'] as num).toDouble(),
        color: m['color'] as int,
        hint: m['hint'] as String?,
        currency: m['currency'] as String?,
        inBalance: ((m['in_balance'] as int?) ?? 1) == 1,
      );
}

class Category {
  final int? id;
  final String name;
  final String icon;
  final int color;
  final bool isIncome;

  const Category({
    this.id,
    required this.name,
    required this.icon,
    required this.color,
    required this.isIncome,
  });

  Color get colorValue => Color(color);

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'icon': icon,
        'color': color,
        'income': isIncome ? 1 : 0,
      };

  factory Category.fromMap(Map<String, Object?> m) => Category(
        id: m['id'] as int?,
        name: m['name'] as String,
        icon: m['icon'] as String,
        color: m['color'] as int,
        isIncome: (m['income'] as int) == 1,
      );
}

class TxItem {
  final int? id;
  final TxType type;
  final double amount;
  final int accountId;
  final int? toAccountId;
  final int? categoryId;
  final String note;
  final int date; // epoch millis
  final bool fromSms; // created from a detected SMS

  const TxItem({
    this.id,
    required this.type,
    required this.amount,
    required this.accountId,
    this.toAccountId,
    this.categoryId,
    this.note = '',
    required this.date,
    this.fromSms = false,
  });

  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(date);

  TxItem withId(int newId) => TxItem(
        id: newId,
        type: type,
        amount: amount,
        accountId: accountId,
        toAccountId: toAccountId,
        categoryId: categoryId,
        note: note,
        date: date,
        fromSms: fromSms,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type.index,
        'amount': amount,
        'account_id': accountId,
        'to_account_id': toAccountId,
        'category_id': categoryId,
        'note': note,
        'date': date,
        'src': fromSms ? 1 : 0,
      };

  factory TxItem.fromMap(Map<String, Object?> m) => TxItem(
        id: m['id'] as int?,
        type: TxType.values[m['type'] as int],
        amount: (m['amount'] as num).toDouble(),
        accountId: m['account_id'] as int,
        toAccountId: m['to_account_id'] as int?,
        categoryId: m['category_id'] as int?,
        note: (m['note'] as String?) ?? '',
        date: m['date'] as int,
        fromSms: (m['src'] as int?) == 1,
      );
}

/// A transaction detected from an SMS, waiting for the user's review.
/// Only parsed fields are kept - never the message text.
class PendingTx {
  final int? id;
  final bool isIncome;
  final double amount;
  final String merchant;
  final int? accountId;
  final int? categoryId;
  final String? last4;
  final String bank;
  final int date;
  final String hash;

  const PendingTx({
    this.id,
    required this.isIncome,
    required this.amount,
    required this.merchant,
    this.accountId,
    this.categoryId,
    this.last4,
    required this.bank,
    required this.date,
    required this.hash,
  });

  DateTime get dateTime => DateTime.fromMillisecondsSinceEpoch(date);

  /// Converts to a ready-to-save transaction on [fallbackAccount] if no
  /// account was matched.
  TxItem toTx(int fallbackAccount) => TxItem(
        type: isIncome ? TxType.income : TxType.expense,
        amount: amount,
        accountId: accountId ?? fallbackAccount,
        categoryId: categoryId,
        note: merchant,
        date: date,
        fromSms: true,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'income': isIncome ? 1 : 0,
        'amount': amount,
        'merchant': merchant,
        'account_id': accountId,
        'category_id': categoryId,
        'last4': last4,
        'bank': bank,
        'date': date,
        'hash': hash,
      };

  factory PendingTx.fromMap(Map<String, Object?> m) => PendingTx(
        id: m['id'] as int?,
        isIncome: (m['income'] as int) == 1,
        amount: (m['amount'] as num).toDouble(),
        merchant: m['merchant'] as String,
        accountId: m['account_id'] as int?,
        categoryId: m['category_id'] as int?,
        last4: m['last4'] as String?,
        bank: (m['bank'] as String?) ?? '',
        date: m['date'] as int,
        hash: m['hash'] as String,
      );
}

/// Monthly budget. A null [categoryId] means the overall monthly budget.
class Budget {
  final int? id;
  final int? categoryId;
  final double cap;

  const Budget({this.id, this.categoryId, required this.cap});

  Map<String, Object?> toMap() =>
      {'id': id, 'category_id': categoryId, 'cap': cap};

  factory Budget.fromMap(Map<String, Object?> m) => Budget(
        id: m['id'] as int?,
        categoryId: m['category_id'] as int?,
        cap: (m['cap'] as num).toDouble(),
      );
}

class Goal {
  final int? id;
  final String name;
  final double target;
  final double saved;
  final int color;

  const Goal({
    this.id,
    required this.name,
    required this.target,
    this.saved = 0,
    required this.color,
  });

  Color get colorValue => Color(color);
  double get progress => target <= 0 ? 0 : (saved / target).clamp(0.0, 1.0);

  Goal copyWith({String? name, double? target, double? saved, int? color}) =>
      Goal(
        id: id,
        name: name ?? this.name,
        target: target ?? this.target,
        saved: saved ?? this.saved,
        color: color ?? this.color,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'target': target,
        'saved': saved,
        'color': color,
      };

  factory Goal.fromMap(Map<String, Object?> m) => Goal(
        id: m['id'] as int?,
        name: m['name'] as String,
        target: (m['target'] as num).toDouble(),
        saved: (m['saved'] as num).toDouble(),
        color: m['color'] as int,
      );
}

class Recurring {
  final int? id;
  final TxType type;
  final double amount;
  final int accountId;
  final int? toAccountId; // only for a transfer: where the money goes
  final int? categoryId;
  final String note;
  final String every; // once | daily | weekly | monthly
  final int next; // epoch millis of next occurrence
  final bool auto; // post by itself; false = ask me (Pay / Skip)

  const Recurring({
    this.id,
    required this.type,
    required this.amount,
    required this.accountId,
    this.toAccountId,
    this.categoryId,
    this.note = '',
    required this.every,
    required this.next,
    this.auto = true,
  });

  Recurring copyWith({int? next}) => Recurring(
        id: id,
        type: type,
        amount: amount,
        accountId: accountId,
        toAccountId: toAccountId,
        categoryId: categoryId,
        note: note,
        every: every,
        next: next ?? this.next,
        auto: auto,
      );

  Map<String, Object?> toMap() => {
        'id': id,
        'type': type.index,
        'amount': amount,
        'account_id': accountId,
        'to_account_id': toAccountId,
        'category_id': categoryId,
        'note': note,
        'every': every,
        'next': next,
        'auto': auto ? 1 : 0,
      };

  factory Recurring.fromMap(Map<String, Object?> m) => Recurring(
        id: m['id'] as int?,
        type: TxType.values[m['type'] as int],
        amount: (m['amount'] as num).toDouble(),
        accountId: m['account_id'] as int,
        toAccountId: m['to_account_id'] as int?,
        categoryId: m['category_id'] as int?,
        note: (m['note'] as String?) ?? '',
        every: m['every'] as String,
        next: m['next'] as int,
        auto: ((m['auto'] as int?) ?? 1) == 1,
      );
}

/// Money lent to someone, or borrowed from someone.
class Loan {
  final int? id;
  final String name; // who
  final bool lent; // true: you lent it (they owe you); false: you borrowed
  final double principal;
  final double interest; // simple flat interest, percent of principal
  final int color;
  final int date; // epoch millis
  final String note;

  const Loan({
    this.id,
    required this.name,
    required this.lent,
    required this.principal,
    this.interest = 0,
    required this.color,
    required this.date,
    this.note = '',
  });

  Color get colorValue => Color(color);

  /// Principal plus flat interest.
  double get total => principal * (1 + interest / 100);

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'lent': lent ? 1 : 0,
        'principal': principal,
        'interest': interest,
        'color': color,
        'date': date,
        'note': note,
      };

  factory Loan.fromMap(Map<String, Object?> m) => Loan(
        id: m['id'] as int?,
        name: m['name'] as String,
        lent: (m['lent'] as int) == 1,
        principal: (m['principal'] as num).toDouble(),
        interest: ((m['interest'] as num?) ?? 0).toDouble(),
        color: m['color'] as int,
        date: m['date'] as int,
        note: (m['note'] as String?) ?? '',
      );
}

/// A repayment (or a top-up) on a [Loan].
/// One deposit into (positive) or withdrawal from (negative) a goal jar.
class GoalLog {
  final int? id;
  final int goalId;
  final double amount;
  final int date;
  final String note;

  const GoalLog({
    this.id,
    required this.goalId,
    required this.amount,
    required this.date,
    this.note = '',
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'goal_id': goalId,
        'amount': amount,
        'date': date,
        'note': note,
      };

  factory GoalLog.fromMap(Map<String, Object?> m) => GoalLog(
        id: m['id'] as int?,
        goalId: m['goal_id'] as int,
        amount: (m['amount'] as num).toDouble(),
        date: m['date'] as int,
        note: (m['note'] as String?) ?? '',
      );
}

class LoanRecord {
  final int? id;
  final int loanId;
  final double amount;
  final int date;
  final String note;

  const LoanRecord({
    this.id,
    required this.loanId,
    required this.amount,
    required this.date,
    this.note = '',
  });

  Map<String, Object?> toMap() => {
        'id': id,
        'loan_id': loanId,
        'amount': amount,
        'date': date,
        'note': note,
      };

  factory LoanRecord.fromMap(Map<String, Object?> m) => LoanRecord(
        id: m['id'] as int?,
        loanId: m['loan_id'] as int,
        amount: (m['amount'] as num).toDouble(),
        date: m['date'] as int,
        note: (m['note'] as String?) ?? '',
      );
}

/// Things you own that hold value: gold, shares, deposits, property, vehicles.
/// Values are entered by hand; [symbol] (optional) lets "Refresh prices" update
/// [value] as quantity x latest price.
class Asset {
  final int? id;
  final String name;
  final String kind; // see kAssetKinds
  final double invested; // what you paid in total
  final double value; // current total value
  final double quantity; // units held (grams, shares...), 0 if not used
  final String symbol; // 'GOLD' or a market ticker such as RELIANCE.NS
  final int color;
  final int date; // when you bought it (epoch millis)
  final int updated; // when the value was last changed (epoch millis)
  final String note;

  const Asset({
    this.id,
    required this.name,
    required this.kind,
    required this.invested,
    required this.value,
    this.quantity = 0,
    this.symbol = '',
    required this.color,
    required this.date,
    required this.updated,
    this.note = '',
  });

  Color get colorValue => Color(color);
  double get gain => value - invested;
  double get gainPct => invested <= 0 ? 0 : gain / invested * 100;

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'kind': kind,
        'invested': invested,
        'value': value,
        'quantity': quantity,
        'symbol': symbol,
        'color': color,
        'date': date,
        'updated': updated,
        'note': note,
      };

  factory Asset.fromMap(Map<String, Object?> m) => Asset(
        id: m['id'] as int?,
        name: m['name'] as String,
        kind: (m['kind'] as String?) ?? 'other',
        invested: ((m['invested'] as num?) ?? 0).toDouble(),
        value: ((m['value'] as num?) ?? 0).toDouble(),
        quantity: ((m['quantity'] as num?) ?? 0).toDouble(),
        symbol: (m['symbol'] as String?) ?? '',
        color: (m['color'] as int?) ?? 0xFF0A6B52,
        date: (m['date'] as int?) ?? 0,
        updated: (m['updated'] as int?) ?? 0,
        note: (m['note'] as String?) ?? '',
      );
}

/// Asset types: key -> label.
const kAssetKinds = <String, String>{
  'gold': 'Gold',
  'silver': 'Silver',
  'stocks': 'Shares',
  'mutual': 'Mutual funds',
  'fd': 'Deposits',
  'retire': 'PF / retirement',
  'property': 'Property',
  'vehicle': 'Vehicle',
  'crypto': 'Crypto',
  'cash': 'Cash in hand',
  'other': 'Other',
};

/// A remembered reason for a transaction, with the amount last used with it.
class ReasonHint {
  final String note;
  final double amount;
  final int count;
  const ReasonHint(this.note, this.amount, this.count);
}
