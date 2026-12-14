import 'package:flutter/material.dart' hide Text;
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/tx.dart';

/// Money you lent or borrowed, with repayments.
class LoansScreen extends StatelessWidget {
  const LoansScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text(tr('Loans'), style: AppText.display(24)),
        actions: [
          IconButton(
            onPressed: () => showLoanSheet(context),
            icon: Icon(Icons.add_rounded, color: t.gold),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          Row(
            children: [
              Expanded(
                  child: _Total(
                      label: 'OWED TO YOU',
                      value: s.money(s.owedToMe),
                      color: Pal.income)),
              const SizedBox(width: 12),
              Expanded(
                  child: _Total(
                      label: 'YOU OWE',
                      value: s.money(s.iOwe),
                      color: Pal.expense)),
            ],
          ).animate().fadeIn().slideY(begin: 0.05),
          const SizedBox(height: 18),
          if (s.loans.isEmpty)
            const EmptyState(
              icon: Icons.handshake_rounded,
              title: 'No loans yet',
              subtitle:
                  'Track money you lent or borrowed and tick off repayments.',
            )
          else
            for (var i = 0; i < s.loans.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _LoanCard(loan: s.loans[i])
                    .animate()
                    .fadeIn(delay: (60 * i).ms)
                    .slideY(begin: 0.05),
              ),
        ],
      ),
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({required this.label, required this.value, required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AuCard(
      borderColor: color.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  color: t.muted,
                  fontSize: 11,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: AppText.display(24, color: color)),
          ),
        ],
      ),
    );
  }
}

class _LoanCard extends StatelessWidget {
  const _LoanCard({required this.loan});
  final Loan loan;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final paid = s.loanPaid(loan);
    final left = s.loanRemaining(loan);
    final progress = loan.total <= 0 ? 1.0 : (paid / loan.total).clamp(0.0, 1.0);
    final done = left <= 0.005;
    return AuCard(
      onTap: () => showLoanDetail(context, loan),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: loan.colorValue.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                    loan.lent
                        ? Icons.call_made_rounded
                        : Icons.call_received_rounded,
                    color: loan.colorValue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(loan.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 2),
                    Text(
                        '${loan.lent ? 'You lent' : 'You borrowed'} · ${Fmt.day(DateTime.fromMillisecondsSinceEpoch(loan.date))}',
                        style: TextStyle(color: t.muted, fontSize: 12.5)),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(done ? 'Settled' : s.money(left),
                      style: AppText.display(20,
                          color: done
                              ? t.muted
                              : (loan.lent ? Pal.income : Pal.expense))),
                  if (!done)
                    Text('of ${s.money(loan.total)}',
                        style: TextStyle(color: t.muted, fontSize: 11.5)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (_, v, __) => LinearProgressIndicator(
                value: v,
                minHeight: 7,
                backgroundColor: t.surface2,
                valueColor: AlwaysStoppedAnimation(loan.colorValue),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> showLoanSheet(BuildContext context, {Loan? edit}) {
  final name = TextEditingController(text: edit?.name ?? '');
  final amount = TextEditingController(
      text: edit == null ? '' : edit.principal.toString());
  final interest = TextEditingController(
      text: edit == null || edit.interest == 0 ? '' : edit.interest.toString());
  final note = TextEditingController(text: edit?.note ?? '');
  var lent = edit?.lent ?? true;
  var color = edit?.color ?? Pal.swatches[1];
  return showAuSheet<void>(
    context,
    title: edit == null ? 'New loan' : 'Edit loan',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            AuChip(
                label: 'I lent',
                icon: Icons.call_made_rounded,
                selected: lent,
                onTap: () => setS(() => lent = true)),
            const SizedBox(width: 8),
            AuChip(
                label: 'I borrowed',
                icon: Icons.call_received_rounded,
                selected: !lent,
                onTap: () => setS(() => lent = false)),
          ]),
          const SizedBox(height: 14),
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
                hintText: tr(lent ? 'Who owes you?' : 'Who did you borrow from?')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(hintText: tr('Amount')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: interest,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration:
                InputDecoration(hintText: tr('Flat interest % (optional)')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: note,
            decoration: InputDecoration(hintText: tr('Note (optional)')),
          ),
          const SizedBox(height: 16),
          SwatchRow(selected: color, onChanged: (c) => setS(() => color = c)),
          const SizedBox(height: 22),
          GoldButton(
            label: edit == null ? 'Add loan' : 'Save changes',
            onTap: () async {
              final n = name.text.trim();
              final a = double.tryParse(amount.text.trim());
              if (n.isEmpty || a == null || a <= 0) {
                toast(ctx, 'Add a name and an amount');
                return;
              }
              final i = double.tryParse(interest.text.trim()) ?? 0;
              final nav = Navigator.of(ctx);
              await ctx.read<AppState>().saveLoan(Loan(
                    id: edit?.id,
                    name: n,
                    lent: lent,
                    principal: a,
                    interest: i < 0 ? 0 : i,
                    color: color,
                    date: edit?.date ?? DateTime.now().millisecondsSinceEpoch,
                    note: note.text.trim(),
                  ));
              nav.pop();
            },
          ),
        ],
      ),
    ),
  );
}

Future<void> showLoanDetail(BuildContext context, Loan loan) {
  return showAuSheet<void>(
    context,
    title: loan.name,
    builder: (ctx) => Consumer<AppState>(
      builder: (ctx, s, _) {
        final t = ctx.t;
        final fresh = s.loans.where((l) => l.id == loan.id).firstOrNull;
        if (fresh == null) return const SizedBox.shrink();
        final records = s.recordsOf(fresh);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                fresh.interest > 0
                    ? '${fresh.lent ? 'Lent' : 'Borrowed'} ${s.money(fresh.principal)} · ${fresh.interest}% interest'
                    : '${fresh.lent ? 'Lent' : 'Borrowed'} ${s.money(fresh.principal)}',
                style: TextStyle(color: t.muted)),
            const SizedBox(height: 4),
            Text('Left: ${s.money(s.loanRemaining(fresh))}',
                style: AppText.display(26)),
            if (fresh.note.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(fresh.note, style: TextStyle(color: t.muted)),
            ],
            const SizedBox(height: 16),
            GoldButton(
              label: fresh.lent ? 'Record repayment received' : 'Record repayment paid',
              icon: Icons.add_rounded,
              onTap: () => _addRecord(ctx, fresh),
            ),
            const SizedBox(height: 16),
            for (final r in records)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                          '${Fmt.day(DateTime.fromMillisecondsSinceEpoch(r.date))}${r.note.isEmpty ? '' : ' · ${r.note}'}',
                          style: TextStyle(color: t.muted)),
                    ),
                    Text(s.money(r.amount),
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => s.deleteLoanRecord(r.id!),
                      icon: Icon(Icons.close_rounded, size: 18, color: t.muted),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                TextButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    showLoanSheet(context, edit: fresh);
                  },
                  icon: const Icon(Icons.edit_rounded, size: 18),
                  label: const Text('Edit'),
                ),
                const Spacer(),
                TextButton.icon(
                  onPressed: () async {
                    final nav = Navigator.of(ctx);
                    await s.deleteLoan(fresh.id!);
                    nav.pop();
                  },
                  style: TextButton.styleFrom(foregroundColor: Pal.expense),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Delete'),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

Future<void> _addRecord(BuildContext context, Loan loan) {
  final amount = TextEditingController();
  final note = TextEditingController();
  return showAuSheet<void>(
    context,
    title: 'Repayment',
    builder: (ctx) => Column(
      children: [
        TextField(
          controller: amount,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(hintText: tr('Amount')),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: note,
          decoration: InputDecoration(hintText: tr('Note (optional)')),
        ),
        const SizedBox(height: 20),
        GoldButton(
          label: 'Save',
          onTap: () async {
            final a = double.tryParse(amount.text.trim());
            if (a == null || a <= 0) {
              toast(ctx, 'Enter an amount');
              return;
            }
            final nav = Navigator.of(ctx);
            await ctx.read<AppState>().addLoanRecord(LoanRecord(
                  loanId: loan.id!,
                  amount: a,
                  date: DateTime.now().millisecondsSinceEpoch,
                  note: note.text.trim(),
                ));
            nav.pop();
          },
        ),
      ],
    ),
  );
}
