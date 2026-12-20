import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import 'add_transaction_sheet.dart';
import 'assets_screen.dart';
import 'home_screen.dart';
import 'insights_screen.dart';
import 'transactions_screen.dart';
import 'update_dialog.dart';
import '../services/update_check.dart';
import '../services/update_notify.dart';
import '../services/widget_sync.dart';
import '../models/models.dart';
import '../widgets/tx.dart';

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with WidgetsBindingObserver {
  int index = 0;
  final PageController _pager = PageController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _takeQuick();
      _offerUpdate();
    });
  }

  /// Back from the home screen: a Quick add button may have been tapped.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      Future<void>.delayed(const Duration(milliseconds: 350), _takeQuick);
    }
  }

  /// The Quick add widget opens the app with the kind of entry to add.
  Future<void> _takeQuick() async {
    final q = await WidgetSync.takeQuick();
    if (q == null || !mounted) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    final type = switch (q) {
      'income' => TxType.income,
      'transfer' => TxType.transfer,
      _ => TxType.expense,
    };
    await showAddTransaction(context, startType: type);
  }

  /// A short while after opening, once the lock is past, see if a newer
  /// Arthiq has been published and offer it.
  Future<void> _offerUpdate() async {
    await Future<void>.delayed(const Duration(seconds: 2));
    if (!mounted) return;
    final found = await UpdatePrompt.find();
    // Do not cover an open sheet or screen.
    if (found != null && mounted && ModalRoute.of(context)?.isCurrent == true) {
      await showUpdateDialog(context, known: found);
    }
    // Then the daily check for when the app is closed. This is where Android
    // asks, once, to allow notifications.
    await UpdateNotify.start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pager.dispose();
    super.dispose();
  }

  /// Bottom bar tap: slide to that page.
  void _go(int i) {
    if (i == index) return;
    HapticFeedback.selectionClick();
    _pager.animateToPage(i,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final pages = <Widget>[
      HomeScreen(onSeeAll: () => _go(1)),
      const TransactionsScreen(),
      const AssetsScreen(),
      const InsightsScreen(),
    ];

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        systemNavigationBarColor: t.surface,
        systemNavigationBarIconBrightness:
            dark ? Brightness.light : Brightness.dark,
      ),
      child: Scaffold(
        extendBody: true,
        // Swipe left or right to move between Home, Activity, Assets and Insights.
        body: PageView(
          controller: _pager,
          onPageChanged: (i) {
            HapticFeedback.selectionClick();
            setState(() => index = i);
          },
          children: [
            for (var i = 0; i < pages.length; i++)
              _KeepAlive(child: TickerMode(enabled: i == index, child: pages[i])),
          ],
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButton: PressScale(
          onTap: () {
            HapticFeedback.lightImpact();
            showAddTransaction(context);
          },
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: context.t.grad,
              boxShadow: [
                BoxShadow(
                  color: context.t.gold.withValues(alpha: 0.38),
                  blurRadius: 26,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Icon(Icons.add_rounded,
                color: context.t.onGold, size: 34),
          ),
        ),
        bottomNavigationBar: BottomAppBar(
          color: t.surface,
          surfaceTintColor: Colors.transparent,
          shape: const CircularNotchedRectangle(),
          notchMargin: 9,
          height: 70,
          padding: EdgeInsets.zero,
          child: Row(
            children: [
              _NavItem(Icons.home_rounded, 'Home', index == 0, () => _go(0)),
              _NavItem(Icons.receipt_long_rounded, 'Activity', index == 1,
                  () => _go(1)),
              const SizedBox(width: 64),
              _NavItem(Icons.workspace_premium_rounded, 'Assets', index == 2,
                  () => _go(2)),
              _NavItem(Icons.donut_large_rounded, 'Insights', index == 3,
                  () => _go(3)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Keeps a page's state (scroll position, loaded data) once it has been built,
/// so swiping back and forth never rebuilds it.
class _KeepAlive extends StatefulWidget {
  const _KeepAlive({required this.child});
  final Widget child;

  @override
  State<_KeepAlive> createState() => _KeepAliveState();
}

class _KeepAliveState extends State<_KeepAlive>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem(this.icon, this.label, this.selected, this.onTap);
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    context.select<AppState, String>((s) => s.language); // relabel on change
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: selected ? 1.12 : 1,
              duration: const Duration(milliseconds: 220),
              child: Icon(icon, size: 24, color: selected ? t.gold : t.muted),
            ),
            const SizedBox(height: 3),
            Text(tr(label),
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? t.gold : t.muted)),
          ],
        ),
      ),
    );
  }
}
