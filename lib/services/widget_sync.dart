import 'package:flutter/services.dart';

/// Sends the few strings and colours shown on the Android home-screen widgets,
/// and picks up which Quick add button opened the app.
class WidgetSync {
  static const _ch = MethodChannel('arthiq/widget');

  static Future<void> push({
    required String amount,
    required String sub,
    required int accent,
  }) async {
    try {
      await _ch.invokeMethod('update', {
        'title': 'ARTHIQ',
        'amount': amount,
        'sub': sub,
        'accent': accent,
      });
    } catch (_) {}
  }

  /// Quick add: three buttons. Shows no amounts.
  static Future<void> pushQuick({
    required String title,
    required String expense,
    required String income,
    required String transfer,
    required int bg,
    required int fg,
    required int muted,
    required int accent,
    required int expenseColor,
    required int incomeColor,
  }) async {
    try {
      await _ch.invokeMethod('quick', {
        'title': title,
        'expense': expense,
        'income': income,
        'transfer': transfer,
        'bg': bg,
        'fg': fg,
        'muted': muted,
        'accent': accent,
        'expenseColor': expenseColor,
        'incomeColor': incomeColor,
      });
    } catch (_) {}
  }

  /// Budget progress. [rows] is a JSON list of {name, sub, pct, color}.
  static Future<void> pushBudgets({
    required String title,
    required String month,
    required String empty,
    required String rows,
    required int bg,
    required int fg,
    required int muted,
    required int track,
  }) async {
    try {
      await _ch.invokeMethod('budgets', {
        'title': title,
        'month': month,
        'empty': empty,
        'rows': rows,
        'bg': bg,
        'fg': fg,
        'muted': muted,
        'track': track,
      });
    } catch (_) {}
  }

  /// "expense", "income" or "transfer" when a Quick add button opened the app,
  /// once; null otherwise.
  static Future<String?> takeQuick() async {
    try {
      return await _ch.invokeMethod<String>('takeQuick');
    } catch (_) {
      return null;
    }
  }
}
