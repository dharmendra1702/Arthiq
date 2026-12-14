import 'package:flutter/material.dart' hide Text;
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'add_transaction_sheet.dart';
import '../widgets/tx.dart';

/// Transactions detected from SMS, waiting for a quick yes / edit / ignore.
class PendingScreen extends StatelessWidget {
  const PendingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text('Detected from SMS', style: AppText.display(22)),
        actions: [
          if (s.pending.isNotEmpty)
            PopupMenuButton<String>(
              color: t.surface2,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              icon: Icon(Icons.more_vert_rounded, color: t.text),
              onSelected: (v) async {
                if (v == 'add') {
                  final before = s.pending.length;
                  await s.acceptAllPending();
                  final left = s.pending.length;
                  if (context.mounted) {
                    toast(
                        context,
                        left == 0
                            ? 'Added $before transactions'
                            : 'Added ${before - left}. $left need an account choice.');
                  }
                } else {
                  await s.ignoreAllPending();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'add', child: Text('Add all')),
                PopupMenuItem(value: 'ignore', child: Text('Ignore all')),
              ],
            ),
        ],
      ),
      body: s.pending.isEmpty
          ? ListView(children: const [
              EmptyState(
                icon: Icons.done_all_rounded,
                title: 'All caught up',
                subtitle:
                    'New bank and UPI alerts show up here when Arthiq spots them.',
              ),
            ])
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
              children: [
                for (var i = 0; i < s.pending.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _PendingCard(p: s.pending[i])
                        .animate()
                        .fadeIn(delay: (i * 50).ms, duration: 350.ms)
                        .slideY(begin: 0.06),
                  ),
              ],
            ),
    );
  }
}

class _PendingCard extends StatelessWidget {
  const _PendingCard({required this.p});
  final PendingTx p;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final cat = s.cat(p.categoryId);
    final acc = s.acc(p.accountId);
    final color = p.isIncome ? Pal.income : (cat?.colorValue ?? t.muted);
    final needsAccount = p.accountId == null && s.accounts.length > 1;

    Future<void> edit() async {
      if (s.accounts.isEmpty) return;
      await showAddTransaction(
        context,
        prefill: p.toTx(s.accounts.first.id!),
        pending: p,
      );
    }

    return AuCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  p.isIncome
                      ? Icons.south_west_rounded
                      : iconFor(cat?.icon ?? 'other'),
                  color: color,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.merchant,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 3),
                    Text(
                      [
                        if (p.bank.isNotEmpty) p.bank,
                        if (p.last4 != null) '•• ${p.last4}',
                        Fmt.day(p.dateTime),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: t.muted, fontSize: 12.5),
                    ),
                  ],
                ),
              ),
              Text(
                '${p.isIncome ? '+' : '-'}${s.money(p.amount)}',
                style: AppText.display(18,
                    color: p.isIncome ? Pal.income : t.text),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Tag(
                icon: iconFor(cat?.icon ?? 'other'),
                label: cat?.name ?? 'Uncategorised',
                color: cat?.colorValue ?? t.muted,
              ),
              _Tag(
                icon: needsAccount
                    ? Icons.help_outline_rounded
                    : iconFor(acc?.kind ?? 'bank'),
                label: needsAccount
                    ? 'Choose account'
                    : (acc?.name ?? s.accounts.first.name),
                color: needsAccount ? Pal.warn : (acc?.colorValue ?? t.muted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              TextButton.icon(
                onPressed: () => s.ignorePending(p),
                icon: Icon(Icons.close_rounded, size: 18, color: t.muted),
                label: Text('Ignore', style: TextStyle(color: t.muted)),
              ),
              const Spacer(),
              TextButton(
                onPressed: edit,
                child: Text('Edit', style: TextStyle(color: t.text)),
              ),
              const SizedBox(width: 4),
              PressScale(
                onTap: needsAccount ? edit : () => s.acceptPending(p),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 22, vertical: 10),
                  decoration: BoxDecoration(
                    gradient: context.t.grad,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(needsAccount ? 'Pick account' : 'Add',
                      style: TextStyle(
                          color: context.t.onGold,
                          fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.label, required this.color});
  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(label,
              style: TextStyle(
                  color: context.t.text,
                  fontSize: 12,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
