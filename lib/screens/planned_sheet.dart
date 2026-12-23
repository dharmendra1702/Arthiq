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
Future<void> showPlannedSheet(BuildContext context, {Recurring? edit}) {
  final s = context.read<AppState>();
  if (s.accounts.isEmpty) {
    toast(context, 'Add an account first');
    return Future.value();
  }
  String plain(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();
  final amount =
      TextEditingController(text: edit == null ? '' : plain(edit.amount));
  final note = TextEditingController(text: edit?.note ?? '');
  var type = edit?.type ?? TxType.expense;
  // An account that was deleted can no longer be picked: fall back to the first.
  var accountId = s.acc(edit?.accountId) != null
      ? edit!.accountId
      : s.accounts.first.id!;
  int? toAccountId = s.acc(edit?.toAccountId) != null ? edit!.toAccountId : null;
  int? categoryId = edit?.categoryId;
  var every = edit?.every ?? 'monthly';
  var auto = edit?.auto ?? false;
  var due = edit != null
      ? DateTime.fromMillisecondsSinceEpoch(edit.next)
      : DateTime.now().add(const Duration(days: 1));
  return showAuSheet<void>(
    context,
    title: 'Planned payment',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final t = ctx.t;
        final cats = s.categoryList;
        final transfer = type == TxType.transfer;
        void pick(TxType v) {
          if (v == TxType.transfer) {
            if (s.accounts.length < 2) {
              toast(ctx, 'Add a second account to plan a transfer');
              return;
            }
            toAccountId ??=
                s.accounts.firstWhere((a) => a.id != accountId).id;
            if (toAccountId == accountId) {
              toAccountId = s.accounts.firstWhere((a) => a.id != accountId).id;
            }
          }
          setS(() => type = v);
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              AuChip(
                  label: 'Expense',
                  color: Pal.expense,
                  selected: type == TxType.expense,
                  onTap: () => pick(TxType.expense)),
              const SizedBox(width: 8),
              AuChip(
                  label: 'Income',
                  color: Pal.income,
                  selected: type == TxType.income,
                  onTap: () => pick(TxType.income)),
              const SizedBox(width: 8),
              AuChip(
                  label: 'Transfer',
                  color: t.gold2,
                  selected: transfer,
                  onTap: () => pick(TxType.transfer)),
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
                  hintText: tr(transfer
                      ? 'What is it? (savings, rent money)'
                      : 'What is it? (rent, Netflix, salary)')),
            ),
            const SizedBox(height: 14),
            if (transfer)
              Text('From',
                  style: TextStyle(
                      color: t.muted, fontWeight: FontWeight.w600, fontSize: 12.5)),
            if (transfer) const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final a in s.accounts)
                AuChip(
                    label: a.name,
                    color: a.colorValue,
                    selected: accountId == a.id,
                    onTap: () => setS(() {
                          accountId = a.id!;
                          if (transfer && toAccountId == accountId) {
                            toAccountId = s.accounts
                                .firstWhere((x) => x.id != accountId)
                                .id;
                          }
                        })),
            ]),
            if (transfer) ...[
              const SizedBox(height: 12),
              Text('To',
                  style: TextStyle(
                      color: t.muted, fontWeight: FontWeight.w600, fontSize: 12.5)),
              const SizedBox(height: 6),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final a in s.accounts)
                  if (a.id != accountId)
                    AuChip(
                        label: a.name,
                        color: a.colorValue,
                        selected: toAccountId == a.id,
                        onTap: () => setS(() => toAccountId = a.id)),
              ]),
            ] else ...[
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in cats)
                  AuChip(
                      label: c.name,
                      color: c.colorValue,
                      selected: categoryId == c.id,
                      onTap: () => setS(() => categoryId = c.id)),
              ]),
            ],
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
              label: '${edit == null ? 'First' : 'Next'} due ${Fmt.day(due)}',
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
                if (transfer &&
                    (toAccountId == null || toAccountId == accountId)) {
                  toast(ctx, 'Pick two different accounts');
                  return;
                }
                final nav = Navigator.of(ctx);
                final item = Recurring(
                  id: edit?.id,
                  type: type,
                  amount: a,
                  accountId: accountId,
                  toAccountId: transfer ? toAccountId : null,
                  categoryId: transfer ? null : categoryId,
                  note: note.text.trim(),
                  every: every,
                  next: DateTime(due.year, due.month, due.day, 9)
                      .millisecondsSinceEpoch,
                  auto: auto,
                );
                if (edit == null) {
                  await s.addRecurring(item);
                } else {
                  await s.saveRecurring(item);
                }
                nav.pop();
              },
            ),
          ],
        );
      },
    ),
  );
}
