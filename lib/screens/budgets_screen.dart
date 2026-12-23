import 'package:flutter/material.dart' hide Text;
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/goal_jar.dart';
import 'goal_jar_screen.dart';
import 'planned_sheet.dart';
import '../widgets/tx.dart';

class BudgetsScreen extends StatefulWidget {
  const BudgetsScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends State<BudgetsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController tabs =
      TabController(length: 3, vsync: this, initialIndex: widget.initialTab);

  @override
  void initState() {
    super.initState();
    tabs.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    tabs.dispose();
    super.dispose();
  }

  void _add() {
    switch (tabs.index) {
      case 0:
        showBudgetSheet(context);
      case 1:
        showGoalSheet(context);
      default:
        toast(context,
            'Add a transaction and choose Daily, Weekly or Monthly to repeat it');
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text('Plan', style: AppText.display(24)),
        bottom: TabBar(
          controller: tabs,
          indicatorColor: t.gold,
          labelColor: t.gold,
          unselectedLabelColor: t.muted,
          dividerColor: t.line,
          tabs: const [
            Tab(text: 'Budgets'),
            Tab(text: 'Goals'),
            Tab(text: 'Planned'),
          ],
        ),
      ),
      floatingActionButton: tabs.index == 2
          ? null
          : FloatingActionButton(
              backgroundColor: t.gold,
              foregroundColor: t.onGold,
              onPressed: _add,
              child: const Icon(Icons.add_rounded),
            ),
      body: TabBarView(
        controller: tabs,
        children: const [_BudgetsTab(), _GoalsTab(), _RecurringTab()],
      ),
    );
  }
}

// ───────────────────────── budgets ─────────────────────────

class _BudgetsTab extends StatelessWidget {
  const _BudgetsTab();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final now = DateTime.now();
    if (s.budgets.isEmpty) {
      return ListView(children: const [
        EmptyState(
          icon: Icons.pie_chart_outline_rounded,
          title: 'No budgets yet',
          subtitle:
              'Set a monthly limit overall or per category and watch it fill up.',
        ),
      ]);
    }
    final sorted = [...s.budgets]
      ..sort((a, b) => (a.categoryId == null ? 0 : 1)
          .compareTo(b.categoryId == null ? 0 : 1));
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
      children: [
        for (var i = 0; i < sorted.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _BudgetTile(budget: sorted[i], month: now)
                .animate()
                .fadeIn(delay: (i * 60).ms, duration: 400.ms)
                .slideY(begin: 0.06),
          ),
      ],
    );
  }
}

class _BudgetTile extends StatelessWidget {
  const _BudgetTile({required this.budget, required this.month});
  final Budget budget;
  final DateTime month;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final cat = s.cat(budget.categoryId);
    final spent = s.spentFor(budget, month);
    final ratio = budget.cap <= 0 ? 0.0 : spent / budget.cap;
    final color = ratio < 0.7
        ? Pal.income
        : ratio < 0.95
            ? Pal.warn
            : Pal.expense;
    final left = budget.cap - spent;

    return AuCard(
      onTap: () => showBudgetSheet(context, edit: budget),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: (cat?.colorValue ?? t.gold).withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  budget.categoryId == null
                      ? Icons.account_balance_wallet_rounded
                      : iconFor(cat?.icon ?? 'other'),
                  color: cat?.colorValue ?? t.gold,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  budget.categoryId == null
                      ? 'Overall budget'
                      : (cat?.name ?? 'Category'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
              Text(Fmt.percent(ratio),
                  style: AppText.display(18, color: color)),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: ratio.clamp(0.0, 1.0)),
              duration: const Duration(milliseconds: 900),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => LinearProgressIndicator(
                value: v,
                minHeight: 9,
                backgroundColor: t.surface2,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text('${s.money(spent)} of ${s.money(budget.cap)}',
                  style: TextStyle(color: t.muted, fontSize: 12.5)),
              const Spacer(),
              Text(
                left >= 0
                    ? '${s.money(left)} left'
                    : '${s.money(-left)} over',
                style: TextStyle(
                    color: left >= 0 ? t.muted : Pal.expense,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> showBudgetSheet(BuildContext context, {Budget? edit}) {
  final cap = TextEditingController(
      text: edit == null ? '' : edit.cap.toStringAsFixed(0));
  int? catId = edit?.categoryId;
  return showAuSheet<void>(
    context,
    title: edit == null ? 'New budget' : 'Edit budget',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final s = ctx.watch<AppState>();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: cap,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                  hintText: tr('Monthly limit'), prefixText: '${s.currency} '),
            ),
            if (edit == null) ...[
              const SizedBox(height: 18),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  AuChip(
                    label: 'Overall',
                    icon: Icons.account_balance_wallet_rounded,
                    selected: catId == null,
                    onTap: () => setS(() => catId = null),
                  ),
                  for (final c in s.categoryList)
                    AuChip(
                      label: c.name,
                      icon: iconFor(c.icon),
                      color: c.colorValue,
                      selected: catId == c.id,
                      onTap: () => setS(() => catId = c.id),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            GoldButton(
              label: 'Save budget',
              onTap: () async {
                final v = double.tryParse(cap.text.trim()) ?? 0;
                if (v <= 0) {
                  toast(ctx, 'Enter a limit above zero');
                  return;
                }
                final nav = Navigator.of(ctx);
                await ctx
                    .read<AppState>()
                    .saveBudget(Budget(categoryId: catId, cap: v));
                nav.pop();
              },
            ),
            if (edit != null) ...[
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  onPressed: () async {
                    final nav = Navigator.of(ctx);
                    await ctx.read<AppState>().deleteBudget(edit.id!);
                    nav.pop();
                  },
                  icon: const Icon(Icons.delete_outline_rounded,
                      color: Pal.expense, size: 20),
                  label: const Text('Delete budget',
                      style: TextStyle(color: Pal.expense)),
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

// ───────────────────────── goals ─────────────────────────

class _GoalsTab extends StatelessWidget {
  const _GoalsTab();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (s.goals.isEmpty) {
      return ListView(children: const [
        EmptyState(
          icon: Icons.flag_rounded,
          title: 'Save for something',
          subtitle: 'Create a goal, then add to it whenever you set money aside.',
        ),
      ]);
    }
    final goals = s.goals;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
      children: [
        for (var i = 0; i < goals.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _GoalTile(goal: goals[i])
                      .animate()
                      .fadeIn(delay: (i * 60).ms, duration: 400.ms)
                      .slideY(begin: 0.06),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: i + 1 < goals.length
                      ? _GoalTile(goal: goals[i + 1])
                          .animate()
                          .fadeIn(delay: ((i + 1) * 60).ms, duration: 400.ms)
                          .slideY(begin: 0.06)
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A goal as a small jar: tap for the big one, or the plus to add straight in.
class _GoalTile extends StatelessWidget {
  const _GoalTile({required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final g = goal;
    final done = g.saved >= g.target;
    return AuCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => GoalJarScreen(goalId: g.id!))),
      child: Column(
        children: [
          GoalJar(
            count: marbleCountFor(g.saved, g.target),
            color: g.colorValue,
            dropZone: 0.22,
          ),
          const SizedBox(height: 10),
          Text(g.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style:
                  const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
          const SizedBox(height: 2),
          Text(
            '${s.money(g.saved, compact: true)} / ${s.money(g.target, compact: true)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: t.muted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: (done ? Pal.income : g.colorValue)
                      .withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(done ? 'Reached' : Fmt.percent(g.progress),
                    style: TextStyle(
                        color: done ? Pal.income : t.text,
                        fontWeight: FontWeight.w700,
                        fontSize: 12)),
              ),
              const Spacer(),
              PressScale(
                onTap: () => showGoalMoneySheet(context, g, add: true),
                child: Container(
                  width: 36,
                  height: 36,
                  decoration:
                      BoxDecoration(shape: BoxShape.circle, color: t.surface2),
                  child: Icon(Icons.add_rounded, color: t.gold, size: 22),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> showGoalSheet(BuildContext context, {Goal? edit}) {
  final name = TextEditingController(text: edit?.name ?? '');
  final target = TextEditingController(
      text: edit == null ? '' : edit.target.toStringAsFixed(0));
  var color = edit?.color ?? Pal.swatches.first;
  return showAuSheet<void>(
    context,
    title: edit == null ? 'New goal' : 'Edit goal',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(hintText: tr('e.g. Goa trip, Laptop')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: target,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
                hintText: tr('Target amount'),
                prefixText: '${ctx.read<AppState>().currency} '),
          ),
          const SizedBox(height: 18),
          SwatchRow(selected: color, onChanged: (c) => setS(() => color = c)),
          const SizedBox(height: 24),
          GoldButton(
            label: edit == null ? 'Create goal' : 'Save changes',
            onTap: () async {
              final n = name.text.trim();
              final tg = double.tryParse(target.text.trim()) ?? 0;
              if (n.isEmpty || tg <= 0) {
                toast(ctx, 'Add a name and a target above zero');
                return;
              }
              final nav = Navigator.of(ctx);
              await ctx.read<AppState>().saveGoal(Goal(
                    id: edit?.id,
                    name: n,
                    target: tg,
                    saved: edit?.saved ?? 0,
                    color: color,
                  ));
              nav.pop();
            },
          ),
          if (edit != null) ...[
            const SizedBox(height: 8),
            Center(
              child: TextButton.icon(
                onPressed: () async {
                  final nav = Navigator.of(ctx);
                  await ctx.read<AppState>().deleteGoal(edit.id!);
                  nav.pop();
                },
                icon: const Icon(Icons.delete_outline_rounded,
                    color: Pal.expense, size: 20),
                label: const Text('Delete goal',
                    style: TextStyle(color: Pal.expense)),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

// ───────────────────────── recurring ─────────────────────────

class _RecurringTab extends StatelessWidget {
  const _RecurringTab();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final due = s.duePlanned;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
      children: [
        GoldButton(
          label: 'Add planned payment',
          icon: Icons.add_rounded,
          onTap: () => showPlannedSheet(context),
        ),
        const SizedBox(height: 16),
        if (s.recurring.isEmpty)
          const EmptyState(
            icon: Icons.event_repeat_rounded,
            title: 'Nothing planned yet',
            subtitle:
                'Plan rent, bills or salary. Post them automatically, or get a Pay / Skip prompt when due.',
          ),
        for (final r in due)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: AuCard(
              onTap: () => showPlannedSheet(context, edit: r),
              borderColor: Pal.warn.withValues(alpha: 0.6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('DUE · ${Fmt.day(DateTime.fromMillisecondsSinceEpoch(r.next))}',
                      style: const TextStyle(
                          color: Pal.warn,
                          fontSize: 11,
                          letterSpacing: 1.4,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 6),
                  Row(children: [
                    Expanded(
                      child: Text(
                          r.note.isNotEmpty
                              ? r.note
                              : (r.type == TxType.transfer
                                  ? 'Transfer'
                                  : (s.cat(r.categoryId)?.name ?? 'Planned')),
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 16)),
                    ),
                    Text(s.money(r.amount), style: AppText.display(20)),
                  ]),
                  if (r.type == TxType.transfer) ...[
                    const SizedBox(height: 4),
                    Text(
                        '${s.acc(r.accountId)?.name ?? ''} → ${s.acc(r.toAccountId)?.name ?? ''}',
                        style: TextStyle(color: t.muted, fontSize: 12.5)),
                  ],
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: GoldButton(
                          label: switch (r.type) {
                            TxType.income => 'Received',
                            TxType.transfer => 'Transfer now',
                            _ => 'Pay',
                          },
                          onTap: () => s.payPlanned(r)),
                    ),
                    const SizedBox(width: 10),
                    TextButton(
                        onPressed: () => s.skipPlanned(r),
                        child: const Text('Skip')),
                  ]),
                ],
              ),
            ),
          ),
        for (var i = 0; i < s.recurring.length; i++)
          Builder(builder: (context) {
            final r = s.recurring[i];
            final cat = s.cat(r.categoryId);
            final next = DateTime.fromMillisecondsSinceEpoch(r.next);
            final color = switch (r.type) {
              TxType.income => Pal.income,
              TxType.transfer => t.gold2,
              _ => Pal.expense,
            };
            final isTransfer = r.type == TxType.transfer;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AuCard(
                onTap: () => showPlannedSheet(context, edit: r),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                          isTransfer
                              ? Icons.swap_horiz_rounded
                              : iconFor(cat?.icon ?? 'other'),
                          color: color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              r.note.isNotEmpty
                                  ? r.note
                                  : (isTransfer
                                      ? 'Transfer'
                                      : (cat?.name ?? 'Recurring')),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15.5)),
                          const SizedBox(height: 3),
                          if (isTransfer) ...[
                            Text(
                                '${s.acc(r.accountId)?.name ?? ''} → ${s.acc(r.toAccountId)?.name ?? ''}',
                                style: TextStyle(color: t.muted, fontSize: 12.5)),
                            const SizedBox(height: 2),
                          ],
                          Text(
                              '${r.every == 'once' ? 'One time' : r.every[0].toUpperCase() + r.every.substring(1)} · ${r.auto ? 'auto' : 'ask first'} · ${Fmt.day(next)}',
                              style: TextStyle(color: t.muted, fontSize: 12.5)),
                        ],
                      ),
                    ),
                    Text(s.money(r.amount),
                        style: AppText.display(17, color: color)),
                    IconButton(
                      onPressed: () => s.deleteRecurring(r.id!),
                      icon: Icon(Icons.close_rounded, color: t.muted, size: 20),
                    ),
                  ],
                ),
              ).animate().fadeIn(delay: (i * 60).ms).slideY(begin: 0.06),
            );
          }),
      ],
    );
  }
}
