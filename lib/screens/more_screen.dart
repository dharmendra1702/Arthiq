import 'package:flutter/material.dart' hide Text;
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../l10n/strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'accounts_screen.dart';
import 'budgets_screen.dart';
import 'categories_screen.dart';
import 'exchange_rates_screen.dart';
import 'loans_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import '../widgets/tx.dart';

/// Opens the More page, sliding in from the right.
Future<void> openMore(BuildContext context) {
  return Navigator.of(context).push(PageRouteBuilder<void>(
    transitionDuration: const Duration(milliseconds: 320),
    reverseTransitionDuration: const Duration(milliseconds: 260),
    pageBuilder: (_, __, ___) => const MoreScreen(asPage: true),
    transitionsBuilder: (_, a, __, child) => SlideTransition(
      position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
          .animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
      child: child,
    ),
  ));
}

/// Round menu button for the top-right corner of the main screens.
class MoreButton extends StatelessWidget {
  const MoreButton({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return IconButton.filledTonal(
      tooltip: tr('More'),
      style: IconButton.styleFrom(backgroundColor: t.surface2),
      onPressed: () => openMore(context),
      icon: Icon(Icons.apps_rounded, color: t.gold, size: 20),
    );
  }
}

class MoreScreen extends StatelessWidget {
  const MoreScreen({super.key, this.asPage = false});
  final bool asPage;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;

    Widget item(IconData icon, String title, String sub, Widget page, int i) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AuCard(
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => page)),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: t.gold.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(icon, color: t.gold),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr(title),
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16)),
                      const SizedBox(height: 3),
                      Text(sub,
                          style: TextStyle(color: t.muted, fontSize: 12.5)),
                    ],
                  ),
                ),
                Icon(Icons.chevron_right_rounded, color: t.muted),
              ],
            ),
          ).animate().fadeIn(delay: (80 + i * 70).ms).slideY(begin: 0.06),
        );

    final body = SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 60),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 22),
            child: Row(
              children: [
                if (asPage)
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                GoldText('Arthiq', style: AppText.display(34)),
                const Spacer(),
                Text(s.currency.trim(),
                    style: AppText.display(22, color: t.muted)),
              ],
            ),
          ),
          item(Icons.account_balance_wallet_rounded, 'Accounts',
              s.accounts.length == 1 ? '1 account' : '${s.accounts.length} accounts',
              const AccountsScreen(), 0),
          item(Icons.pie_chart_rounded, 'Budgets',
              'Monthly limits by category', const BudgetsScreen(), 1),
          item(Icons.flag_rounded, 'Goals', 'Save towards what matters',
              const BudgetsScreen(initialTab: 1), 2),
          item(Icons.event_repeat_rounded, 'Planned payments',
              'Bills and income, automatic or ask-first',
              const BudgetsScreen(initialTab: 2), 3),
          item(Icons.category_rounded, 'Categories',
              'Edit icons, colours and names', const CategoriesScreen(), 4),
          item(Icons.currency_exchange_rounded, 'Exchange rates',
              s.foreignCurrencies.isEmpty
                  ? 'For accounts in other currencies'
                  : s.foreignCurrencies.length == 1 ? '1 other currency' : '${s.foreignCurrencies.length} other currencies',
              const ExchangeRatesScreen(), 4),
          item(Icons.handshake_rounded, 'Loans',
              s.loans.isEmpty
                  ? 'Money you lent or borrowed'
                  : s.loans.length == 1 ? '1 loan' : '${s.loans.length} loans',
              const LoansScreen(), 4),
          item(Icons.search_rounded, 'Reports & search',
              'Find anything, filter and total it', const ReportsScreen(), 5),
          item(Icons.tune_rounded, 'Settings',
              kSmsEnabled
                  ? 'Tracking, theme, backup and export'
                  : 'Theme, backup and export',
              const SettingsScreen(),
              6),
        ],
      ),
    );
    return asPage ? Scaffold(backgroundColor: t.bg, body: body) : body;
  }
}
