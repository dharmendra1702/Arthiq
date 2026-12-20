import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/goal_jar.dart';
import '../widgets/tx_tile.dart';
import 'accounts_screen.dart';
import 'budgets_screen.dart';
import 'goal_jar_screen.dart';
import 'pending_screen.dart';
import 'more_screen.dart';
import 'vault_screen.dart';
import 'tracking_screen.dart';
import '../widgets/tx.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.onSeeAll});
  final VoidCallback onSeeAll;

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 5) return 'Late night';
    if (h < 12) return tr('Good morning');
    if (h < 17) return tr('Good afternoon');
    return tr('Good evening');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final now = DateTime.now();
    final recent = s.txs.take(6).toList();

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 130),
        children: [
          Row(
            children: [
              const _SecretMark(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_greeting(),
                        style: AppText.hand(23, color: t.muted)),
                    Text(
                      s.userName.isEmpty ? 'Arthiq' : s.userName,
                      style: AppText.display(27),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                style: IconButton.styleFrom(backgroundColor: t.surface2),
                onPressed: () => s.setHide(!s.hideBalance),
                icon: Icon(
                  s.hideBalance
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                  color: t.gold,
                  size: 20,
                ),
              ),
              const SizedBox(width: 8),
              const MoreButton(),
            ],
          ),
          const SizedBox(height: 20),
          _BalanceCard(state: s, month: now)
              .animate()
              .fadeIn(duration: 550.ms, delay: 80.ms)
              .slideY(begin: 0.08, curve: Curves.easeOutCubic),
          if (s.trackMode == 'unset')
            const _TrackPrompt()
                .animate()
                .fadeIn(duration: 500.ms, delay: 140.ms)
                .slideY(begin: 0.08),
          if (s.smsOn && s.pending.isNotEmpty)
            _PendingBanner(count: s.pending.length)
                .animate()
                .fadeIn(duration: 450.ms)
                .slideY(begin: 0.08),
          SectionHeader('Accounts',
              action: 'Manage',
              onAction: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const AccountsScreen()))),
          SizedBox(
            height: 96,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: s.accounts.length + 1,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (ctx, i) {
                if (i == s.accounts.length) {
                  return SizedBox(
                    width: 96,
                    child: AuCard(
                      padding: EdgeInsets.zero,
                      onTap: () => showAccountSheet(context),
                      child: Center(
                          child: Icon(Icons.add_rounded, color: t.gold, size: 28)),
                    ),
                  );
                }
                final a = s.accounts[i];
                return SizedBox(
                  width: 158,
                  child: AuCard(
                    padding: const EdgeInsets.all(14),
                    radius: 22,
                    onTap: () => showAccountSheet(context, edit: a),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Icon(iconFor(a.kind), size: 18, color: a.colorValue),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(a.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: t.muted,
                                      fontWeight: FontWeight.w600,
                                      fontSize: 13)),
                            ),
                          ],
                        ),
                        Text(s.moneyIn(s.balanceOf(a), a.currency),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.display(20)),
                      ],
                    ),
                  ),
                ).animate().fadeIn(delay: (120 + i * 60).ms).slideX(begin: 0.1);
              },
            ),
          ),
          _PaceCard(state: s, month: now)
              .animate()
              .fadeIn(duration: 500.ms, delay: 200.ms),
          if (s.goals.isNotEmpty) ...[
            SectionHeader('Closest goal',
                action: 'All goals',
                onAction: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const BudgetsScreen(initialTab: 1)))),
            _GoalJarCard(goal: _closestGoal(s.goals))
                .animate()
                .fadeIn(duration: 500.ms, delay: 240.ms),
          ],
          SectionHeader('Recent activity',
              action: s.txs.isEmpty ? null : 'See all', onAction: onSeeAll),
          if (recent.isEmpty)
            const EmptyState(
              icon: Icons.auto_awesome_rounded,
              title: 'A clean slate',
              subtitle: 'Tap the + button to record your first transaction.',
            )
          else
            for (var i = 0; i < recent.length; i++)
              TxTile(tx: recent[i])
                  .animate()
                  .fadeIn(duration: 400.ms, delay: (240 + i * 50).ms)
                  .slideY(begin: 0.08),
        ],
      ),
    );
  }
}

/// One-time prompt: pick Manual only or set up SMS tracking.
class _TrackPrompt extends StatelessWidget {
  const _TrackPrompt();

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = context.read<AppState>();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: AuCard(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [t.gold.withValues(alpha: 0.16), t.surface],
        ),
        borderColor: t.gold.withValues(alpha: 0.4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.sms_rounded, color: t.gold, size: 22),
                const SizedBox(width: 10),
                Text('Track automatically?', style: AppText.display(19)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Let Arthiq read bank and UPI messages on this phone, or keep everything manual. You can change this any time in Settings.',
              style: TextStyle(color: t.muted, height: 1.4, fontSize: 13.5),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: PressScale(
                    onTap: () => s.setTrackMode('manual'),
                    child: Container(
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(15),
                        border: Border.all(color: t.line),
                        color: t.surface2,
                      ),
                      child: const Text('Manual only',
                          style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PressScale(
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => const TrackingScreen())),
                    child: Container(
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        gradient: context.t.grad,
                        borderRadius: BorderRadius.circular(15),
                      ),
                      child: const Text('Set up SMS',
                          style: TextStyle(
                              color: Color(0xFF1A1405),
                              fontWeight: FontWeight.w800)),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows how many SMS detections are waiting for review.
class _PendingBanner extends StatelessWidget {
  const _PendingBanner({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: AuCard(
        borderColor: t.gold.withValues(alpha: 0.5),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const PendingScreen())),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                gradient: context.t.grad,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(Icons.auto_awesome_rounded,
                  color: Color(0xFF1A1405), size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                      count == 1 ? '1 transaction detected' : '$count transactions detected',
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 15.5)),
                  const SizedBox(height: 2),
                  Text('Found in your SMS · tap to review',
                      style: TextStyle(color: t.muted, fontSize: 12.5)),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: t.gold),
          ],
        ),
      ),
    );
  }
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.state, required this.month});
  final AppState state;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final inc = state.total(TxType.income, month);
    final exp = state.total(TxType.expense, month);
    const ink = Color(0xFFF7F2E7);
    const soft = Color(0xB3FFFFFF);

    return ClipRRect(
      borderRadius: BorderRadius.circular(30),
      child: Container(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [context.t.heroA, context.t.heroB, context.t.heroC],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          borderRadius: BorderRadius.circular(30),
        ),
        child: Stack(
          children: [
            Positioned(
              right: -70,
              top: -80,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    context.t.gold2.withValues(alpha: 0.22),
                    Colors.transparent,
                  ]),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(tr('TOTAL BALANCE'),
                        style: TextStyle(
                            color: soft,
                            fontSize: 11.5,
                            letterSpacing: 1.8,
                            fontWeight: FontWeight.w700)),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(Fmt.month(month),
                          style: const TextStyle(color: soft, fontSize: 11.5)),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                state.hideBalance
                    ? Text('${state.currency} ••••••',
                        style: AppText.display(42, color: ink))
                    : AnimatedAmount(
                        value: state.totalBalance,
                        format: (v) => Fmt.money(v, state.currency),
                        style: AppText.display(42, color: ink),
                      ),
                const SizedBox(height: 22),
                Row(
                  children: [
                    Expanded(
                        child: _Flow(
                            label: 'Income',
                            value: state.incomeMoney(inc),
                            icon: Icons.south_west_rounded,
                            color: const Color(0xFF7FE0BF),
                            ink: ink)),
                    Container(
                        width: 1,
                        height: 38,
                        color: Colors.white.withValues(alpha: 0.10)),
                    const SizedBox(width: 18),
                    Expanded(
                        child: _Flow(
                            label: 'Spent',
                            value: state.money(exp),
                            icon: Icons.north_east_rounded,
                            color: const Color(0xFFFF9AA2),
                            ink: ink)),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Flow extends StatelessWidget {
  const _Flow(
      {required this.label,
      required this.value,
      required this.icon,
      required this.color,
      required this.ink});
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final Color ink;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15), shape: BoxShape.circle),
          child: Icon(icon, color: color, size: 17),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr(label),
                  style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12)),
              const SizedBox(height: 2),
              Text(value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.display(17, color: ink)),
            ],
          ),
        ),
      ],
    );
  }
}

/// This month's spending pace, with the overall budget if one is set.
class _PaceCard extends StatelessWidget {
  const _PaceCard({required this.state, required this.month});
  final AppState state;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final spent = state.total(TxType.expense, month);
    if (spent <= 0) return const SizedBox.shrink();

    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final forecast = spent / month.day * days;
    final overall =
        state.budgets.where((b) => b.categoryId == null).firstOrNull;
    final ratio = overall == null ? 0.0 : (spent / overall.cap).clamp(0.0, 1.0);
    final barColor = ratio < 0.7
        ? Pal.income
        : ratio < 0.95
            ? Pal.warn
            : Pal.expense;

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: AuCard(
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => const BudgetsScreen())),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.speed_rounded, color: t.gold, size: 20),
                const SizedBox(width: 8),
                Text('Spending pace',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const Spacer(),
                Icon(Icons.chevron_right_rounded, color: t.muted),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'At this rate you will spend about ${state.money(forecast)} by the end of the month.',
              style: TextStyle(color: t.muted, height: 1.4),
            ),
            if (overall != null) ...[
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: ratio),
                  duration: const Duration(milliseconds: 900),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => LinearProgressIndicator(
                    value: v,
                    minHeight: 8,
                    backgroundColor: t.surface2,
                    valueColor: AlwaysStoppedAnimation(barColor),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                '${state.money(spent)} of ${state.money(overall.cap)} budget',
                style: TextStyle(color: t.muted, fontSize: 12.5),
              ),
            ],
          ],
        ),
      ),
    );
  }
}


/// The Arthiq mark. Nothing about it looks like a button, but tapping it five
/// times quickly opens the private vault.
class _SecretMark extends StatefulWidget {
  const _SecretMark();
  @override
  State<_SecretMark> createState() => _SecretMarkState();
}

class _SecretMarkState extends State<_SecretMark> {
  int _taps = 0;
  DateTime _first = DateTime.fromMillisecondsSinceEpoch(0);

  void _tap() {
    final now = DateTime.now();
    if (now.difference(_first).inMilliseconds > 2500) {
      _first = now;
      _taps = 0;
    }
    _taps++;
    if (_taps >= 5) {
      _taps = 0;
      HapticFeedback.mediumImpact();
      openVault(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: Image.asset('assets/brand/mark.png', height: 40, width: 56, fit: BoxFit.contain),
    );
  }
}


/// The goal nearest to done; if every goal is reached, the first one.
Goal _closestGoal(List<Goal> goals) {
  Goal? best;
  for (final g in goals) {
    if (g.saved >= g.target) continue;
    if (best == null || g.progress > best.progress) best = g;
  }
  return best ?? goals.first;
}

/// A small live jar for one goal on Home. Tap it for the big jar.
class _GoalJarCard extends StatelessWidget {
  const _GoalJarCard({required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final g = goal;
    final count = marbleCountFor(g.saved, g.target);
    final left = (g.target - g.saved).clamp(0.0, double.infinity).toDouble();
    final done = g.saved >= g.target;
    return AuCard(
      padding: const EdgeInsets.all(16),
      onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => GoalJarScreen(goalId: g.id!))),
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: GoalJar(
              count: count,
              color: g.colorValue,
              dropZone: 0.2,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(g.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.display(20)),
                const SizedBox(height: 4),
                Text(
                  '${s.money(g.saved)} / ${s.money(g.target)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.muted, fontSize: 13),
                ),
                const SizedBox(height: 10),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: g.progress,
                    minHeight: 6,
                    backgroundColor: t.surface2,
                    valueColor: AlwaysStoppedAnimation(g.colorValue),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  done
                      ? tr('Goal reached')
                      : trf('{} to go', [s.money(left)]),
                  style: TextStyle(
                      color: done ? Pal.income : t.muted,
                      fontWeight: FontWeight.w600,
                      fontSize: 12.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
