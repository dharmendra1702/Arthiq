import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/goal_jar.dart';
import '../widgets/tx.dart';
import 'budgets_screen.dart' show showGoalSheet;

/// One goal as a big glass jar, with its history underneath.
class GoalJarScreen extends StatelessWidget {
  const GoalJarScreen({super.key, required this.goalId});
  final int goalId;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final g = s.goalById(goalId);
    if (g == null) {
      // The goal was deleted from the edit sheet: leave this screen too.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) Navigator.of(context).maybePop();
      });
      return Scaffold(backgroundColor: t.bg);
    }
    final count = marbleCountFor(g.saved, g.target);
    final unit = g.target / kJarMarbles;
    final reached = g.saved >= g.target;
    final logs = s.logsOf(g);

    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text(g.name, style: AppText.display(24)),
        actions: [
          IconButton(
            tooltip: tr('Edit goal'),
            onPressed: () => showGoalSheet(context, edit: g),
            icon: Icon(Icons.edit_outlined, color: t.muted),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 48),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 270),
              child: GoalJar(
                count: count,
                color: g.colorValue,
                dropZone: 0.32,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(s.money(g.saved), style: AppText.display(36)),
          ),
          const SizedBox(height: 2),
          Center(
            child: Text(
              trf('of {}', [s.money(g.target)]),
              style: TextStyle(color: t.muted, fontSize: 14),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: reached
                ? Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: Pal.income.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(30),
                    ),
                    child: Text('Goal reached',
                        style: const TextStyle(
                            color: Pal.income,
                            fontWeight: FontWeight.w700,
                            fontSize: 13)),
                  )
                : Text(
                    trf('{} of {} marbles · {} each', [
                      count,
                      kJarMarbles,
                      s.money(unit, compact: true),
                    ]),
                    style: TextStyle(color: t.muted, fontSize: 12.5),
                  ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: GoldButton(
                  label: 'Add savings',
                  icon: Icons.add_rounded,
                  onTap: () => showGoalMoneySheet(context, g, add: true),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: PressScale(
                  onTap: () => showGoalMoneySheet(context, g, add: false),
                  child: Container(
                    height: 54,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: t.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: t.line),
                    ),
                    child: Text('Withdraw',
                        style: TextStyle(
                            color: t.text,
                            fontWeight: FontWeight.w700,
                            fontSize: 15)),
                  ),
                ),
              ),
            ],
          ),
          const SectionHeader('History'),
          if (logs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Text(
                'Every deposit and withdrawal will be listed here.',
                style: TextStyle(color: t.muted, height: 1.4),
              ),
            )
          else
            for (final l in logs)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _LogRow(log: l),
              ),
        ],
      ),
    );
  }
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.log});
  final GoalLog log;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final s = context.watch<AppState>();
    final up = log.amount >= 0;
    final c = up ? Pal.income : Pal.expense;
    final when = DateTime.fromMillisecondsSinceEpoch(log.date);
    return AuCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      radius: 18,
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.withValues(alpha: 0.14),
            ),
            child: Icon(
              up ? Icons.south_rounded : Icons.north_rounded,
              color: c,
              size: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(up ? 'Added' : 'Withdrawn',
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 14.5)),
                const SizedBox(height: 2),
                Text(
                  log.note.isEmpty
                      ? '${Fmt.fullDate(when)} · ${Fmt.time(when)}'
                      : '${log.note} · ${Fmt.day(when)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: t.muted, fontSize: 12),
                ),
              ],
            ),
          ),
          Text(
            '${up ? '+' : '−'}${s.money(log.amount.abs())}',
            style: TextStyle(
                color: c, fontWeight: FontWeight.w700, fontSize: 15),
          ),
        ],
      ),
    );
  }
}

/// Add money to a goal, or take some out. Marbles drop in or pop out of the
/// jar as soon as the sheet closes.
Future<void> showGoalMoneySheet(BuildContext context, Goal g,
    {required bool add}) {
  final amount = TextEditingController();
  final note = TextEditingController();
  return showAuSheet<void>(
    context,
    title: add ? 'Add savings' : 'Withdraw',
    builder: (ctx) {
      final s = ctx.read<AppState>();
      final t = ctx.t;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            add
                ? trf('Into {}', [g.name])
                : trf('Out of {}. {} is in the jar.', [g.name, s.money(g.saved, mask: false)]),
            style: TextStyle(color: t.muted, height: 1.4),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
                hintText: tr('Amount'), prefixText: '${s.currency} '),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(hintText: tr('Note (optional)')),
          ),
          const SizedBox(height: 22),
          GoldButton(
            label: add ? 'Add to jar' : 'Take out',
            onTap: () async {
              final v = double.tryParse(amount.text.trim()) ?? 0;
              if (v <= 0) {
                toast(ctx, 'Enter an amount above zero');
                return;
              }
              if (!add && v > g.saved) {
                toast(ctx, 'There is not that much in this jar');
                return;
              }
              final nav = Navigator.of(ctx);
              await s.contribute(g, add ? v : -v, note: note.text.trim());
              nav.pop();
            },
          ),
        ],
      );
    },
  );
}
