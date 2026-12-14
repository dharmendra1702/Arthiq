import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/tx.dart';

/// Create a planned payment: one time or repeating, posted automatically
/// or only when you tap Pay.
Future<void> showPlannedSheet(BuildContext context) {
  final s = context.read<AppState>();
  if (s.accounts.isEmpty) {
    toast(context, 'Add an account first');
    return Future.value();
  }
  final amount = TextEditingController();
  final note = TextEditingController();
  var income = false;
  var accountId = s.accounts.first.id!;
  int? categoryId;
  var every = 'monthly';
  var auto = false;
  var due = DateTime.now().add(const Duration(days: 1));
  return showAuSheet<void>(
    context,
    title: 'Planned payment',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final t = ctx.t;
        final cats = s.categoriesFor(income);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              AuChip(
                  label: 'Expense',
                  color: Pal.expense,
                  selected: !income,
                  onTap: () => setS(() {
                        income = false;
                        categoryId = null;
                      })),
              const SizedBox(width: 8),
              AuChip(
                  label: 'Income',
                  color: Pal.income,
                  selected: income,
                  onTap: () => setS(() {
                        income = true;
                        categoryId = null;
                      })),
            ]),
            const SizedBox(height: 14),
            TextField(
              controller: amount,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(hintText: tr('Amount')),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: note,
              decoration: InputDecoration(
                  hintText: tr('What is it? (rent, Netflix, salary)')),
            ),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in s.accounts)
                AuChip(
                    label: a.name,
                    color: a.colorValue,
                    selected: accountId == a.id,
                    onTap: () => setS(() => accountId = a.id!)),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in cats)
                AuChip(
                    label: c.name,
                    color: c.colorValue,
                    selected: categoryId == c.id,
                    onTap: () => setS(() => categoryId = c.id)),
            ]),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final e in const ['once', 'daily', 'weekly', 'monthly'])
                AuChip(
                    label: e == 'once'
                        ? 'One time'
                        : e[0].toUpperCase() + e.substring(1),
                    selected: every == e,
                    onTap: () => setS(() => every = e)),
            ]),
            const SizedBox(height: 10),
            AuChip(
              label: 'First due ${Fmt.day(due)}',
              icon: Icons.event_rounded,
              selected: true,
              onTap: () async {
                final p = await showDatePicker(
                  context: ctx,
                  initialDate: due,
                  firstDate: DateTime.now().subtract(const Duration(days: 365)),
                  lastDate: DateTime.now().add(const Duration(days: 3650)),
                );
                if (p != null) setS(() => due = p);
              },
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Post automatically',
                  style: TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                  auto
                      ? 'Added on the due date by itself'
                      : 'Waits for you to tap Pay or Skip',
                  style: TextStyle(color: t.muted, fontSize: 12.5)),
              value: auto,
              onChanged: (v) => setS(() => auto = v),
            ),
            const SizedBox(height: 8),
            GoldButton(
              label: 'Save planned payment',
              onTap: () async {
                final a = double.tryParse(amount.text.trim());
                if (a == null || a <= 0) {
                  toast(ctx, 'Enter an amount');
                  return;
                }
                final nav = Navigator.of(ctx);
                await s.addRecurring(Recurring(
                  type: income ? TxType.income : TxType.expense,
                  amount: a,
                  accountId: accountId,
                  categoryId: categoryId,
                  note: note.text.trim(),
                  every: every,
                  next: DateTime(due.year, due.month, due.day, 9)
                      .millisecondsSinceEpoch,
                  auto: auto,
                ));
                nav.pop();
              },
            ),
          ],
        );
      },
    ),
  );
}
