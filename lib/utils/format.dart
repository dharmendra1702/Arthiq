import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/strings.dart';

const Map<String, IconData> kIcons = {
  'food': Icons.restaurant_rounded,
  'coffee': Icons.local_cafe_rounded,
  'groceries': Icons.shopping_basket_rounded,
  'transport': Icons.directions_car_rounded,
  'fuel': Icons.local_gas_station_rounded,
  'shopping': Icons.shopping_bag_rounded,
  'bills': Icons.receipt_long_rounded,
  'rent': Icons.home_rounded,
  'health': Icons.favorite_rounded,
  'fitness': Icons.fitness_center_rounded,
  'entertainment': Icons.movie_rounded,
  'travel': Icons.flight_rounded,
  'education': Icons.school_rounded,
  'gifts': Icons.card_giftcard_rounded,
  'subscriptions': Icons.autorenew_rounded,
  'salary': Icons.work_rounded,
  'freelance': Icons.laptop_mac_rounded,
  'investment': Icons.trending_up_rounded,
  'interest': Icons.savings_rounded,
  'other': Icons.category_rounded,
  'cash': Icons.payments_rounded,
  'bank': Icons.account_balance_rounded,
  'card': Icons.credit_card_rounded,
  'wallet': Icons.account_balance_wallet_rounded,
  'savings': Icons.savings_rounded,
  'transfer': Icons.swap_horiz_rounded,
};

IconData iconFor(String key) => kIcons[key] ?? Icons.category_rounded;

/// Icons offered when creating a custom category.
const List<String> kCategoryIconChoices = [
  'food', 'coffee', 'groceries', 'transport', 'fuel', 'shopping', 'bills',
  'rent', 'health', 'fitness', 'entertainment', 'travel', 'education',
  'gifts', 'subscriptions', 'salary', 'freelance', 'investment', 'other',
];

class Fmt {
  static String money(double v, String cur, {bool compact = false}) {
    // Rounding noise such as -0.001 must read as a plain 0, never "-0".
    final whole0 = v.abs() < 0.005;
    final neg = !whole0 && v < 0;
    final a = whole0 ? 0.0 : v.abs();
    String body;
    if (compact) {
      body = _compact(a);
    } else {
      final whole = a == a.roundToDouble();
      body = NumberFormat.decimalPatternDigits(
        locale: 'en_IN',
        decimalDigits: whole ? 0 : 2,
      ).format(a);
    }
    return '${neg ? '-' : ''}$cur$body';
  }

  /// 1.2K, 12L, 1.5Cr (Indian grouping). The unit letters are translated.
  static String _compact(double a) {
    String f(double v) {
      final s = v.toStringAsFixed(v >= 100 ? 0 : 1);
      return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
    }

    if (a >= 1e7) return '${f(a / 1e7)}${tr('Cr')}';
    if (a >= 1e5) return '${f(a / 1e5)}${tr('L')}';
    if (a >= 1e3) return '${f(a / 1e3)}${tr('K')}';
    return NumberFormat.decimalPatternDigits(
      locale: 'en_IN',
      decimalDigits: a == a.roundToDouble() ? 0 : 2,
    ).format(a);
  }

  static String get _loc => L10n.code;

  static String time(DateTime d) => DateFormat.jm(_loc).format(d);

  /// Full date for editing, e.g. Mon, 14 Dec 2026.
  static String fullDate(DateTime d) => DateFormat('EEE, d MMM y', _loc).format(d);

  static String day(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final that = DateTime(d.year, d.month, d.day);
    final diff = today.difference(that).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat(d.year == now.year ? 'EEE, d MMM' : 'd MMM y', _loc).format(d);
  }

  static String month(DateTime d) => DateFormat('MMMM y', _loc).format(d);
  static String monthShort(DateTime d) => DateFormat('MMM', _loc).format(d);
  static String percent(double v) => '${(v * 100).round()}%';
}
