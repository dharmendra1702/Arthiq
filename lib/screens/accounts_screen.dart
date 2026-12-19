import 'package:flutter/material.dart' hide Text;
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../l10n/strings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/tx.dart';

class AccountsScreen extends StatelessWidget {
  const AccountsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    return Scaffold(
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text(tr('Accounts'), style: AppText.display(24)),
        actions: [
          IconButton(
            onPressed: () => showAccountSheet(context),
            icon: Icon(Icons.add_rounded, color: t.gold),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          AuCard(
            gradient: LinearGradient(colors: [
              t.gold.withValues(alpha: 0.16),
              t.surface,
            ]),
            borderColor: t.gold.withValues(alpha: 0.4),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('NET WORTH',
                          style: TextStyle(
                              color: t.muted,
                              fontSize: 11.5,
                              letterSpacing: 1.6,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 8),
                      AnimatedAmount(
                        value: s.totalBalance,
                        format: (v) => s.hideBalance
                            ? '${s.currency} ••••'
                            : Fmt.money(v, s.currency),
                        style: AppText.display(34),
                        gold: true,
                      ),
                    ],
                  ),
                ),
                Icon(Icons.account_balance_rounded, color: t.gold, size: 34),
              ],
            ),
          ).animate().fadeIn(duration: 450.ms).slideY(begin: 0.06),
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text('Press and hold an account to reorder',
                style: TextStyle(color: t.muted, fontSize: 12)),
          ),
          ReorderableListView(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            onReorder: s.reorderAccounts,
            proxyDecorator: (child, _, __) =>
                Material(color: Colors.transparent, child: child),
            children: [
              for (final a in s.accounts)
                Padding(
                  key: ValueKey('acc-${a.id}'),
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _AccountTile(account: a),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountTile extends StatelessWidget {
  const _AccountTile({required this.account});
  final Account account;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final a = account;
    final bal = s.balanceOf(a);
    return AuCard(
      onTap: () => showAccountSheet(context, edit: a),
      child: Row(
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: a.colorValue.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(iconFor(a.kind), color: a.colorValue),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.name,
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 16)),
                const SizedBox(height: 3),
                Text(
                    '${a.kind[0].toUpperCase()}${a.kind.substring(1)}${(a.hint ?? '').isEmpty ? '' : ' · •• ${a.hint}'}',
                    style: TextStyle(color: t.muted, fontSize: 12.5)),
              ],
            ),
          ),
          Text(s.moneyIn(bal, a.currency),
              style: AppText.display(20, color: t.text)),
        ],
      ),
    );
  }
}

Future<void> showAccountSheet(BuildContext context, {Account? edit}) {
  final name = TextEditingController(text: edit?.name ?? '');
  final initial = TextEditingController(
      text: edit == null || edit.initial == 0 ? '' : edit.initial.toString());
  final hint = TextEditingController(text: edit?.hint ?? '');
  final cur = TextEditingController(text: edit?.currency ?? '');
  var inBalance = edit?.inBalance ?? true;
  var kind = edit?.kind ?? 'bank';
  var color = edit?.color ?? Pal.swatches[1];
  const kinds = ['cash', 'bank', 'card', 'wallet', 'savings'];

  return showAuSheet<void>(
    context,
    title: edit == null ? 'New account' : 'Edit account',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(hintText: tr('Account name')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: initial,
            keyboardType: const TextInputType.numberWithOptions(
                decimal: true, signed: true),
            decoration: InputDecoration(
                hintText: tr('Starting balance (optional)')),
          ),
          if (kSmsEnabled) ...[
            const SizedBox(height: 12),
            TextField(
              controller: hint,
              keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: InputDecoration(
                hintText: tr('Last 4 digits of account/card (for SMS)'),
                counterText: '',
                prefixIcon: Icon(Icons.sms_rounded),
              ),
            ),
          ],
          const SizedBox(height: 12),
          TextField(
            controller: cur,
            maxLength: 5,
            decoration: InputDecoration(
              hintText: tr('Currency symbol (empty = main currency)'),
              counterText: '',
              prefixIcon: Icon(Icons.currency_exchange_rounded),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Include in total balance',
                style: TextStyle(fontWeight: FontWeight.w600)),
            value: inBalance,
            onChanged: (v) => setS(() => inBalance = v),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in kinds)
                AuChip(
                  label: k[0].toUpperCase() + k.substring(1),
                  icon: iconFor(k),
                  selected: kind == k,
                  onTap: () => setS(() => kind = k),
                ),
            ],
          ),
          const SizedBox(height: 18),
          SwatchRow(selected: color, onChanged: (c) => setS(() => color = c)),
          const SizedBox(height: 24),
          GoldButton(
            label: edit == null ? 'Create account' : 'Save changes',
            onTap: () async {
              final n = name.text.trim();
              if (n.isEmpty) {
                toast(ctx, 'Give the account a name');
                return;
              }
              final h = hint.text.trim();
              if (h.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(h)) {
                toast(ctx, 'Enter exactly 4 digits, or leave it empty');
                return;
              }
              final nav = Navigator.of(ctx);
              await ctx.read<AppState>().saveAccount(Account(
                    id: edit?.id,
                    name: n,
                    kind: kind,
                    initial: double.tryParse(initial.text.trim()) ?? 0,
                    color: color,
                    hint: h.isEmpty ? null : h,
                    currency: cur.text.trim().isEmpty ? null : cur.text.trim(),
                    inBalance: inBalance,
                  ));
              nav.pop();
            },
          ),
          if (edit != null) ...[
            const SizedBox(height: 10),
            Center(
              child: TextButton.icon(
                onPressed: () => showAdjustBalance(ctx, edit),
                icon: Icon(Icons.tune_rounded, color: ctx.t.gold, size: 20),
                label: Text('Adjust balance',
                    style: TextStyle(color: ctx.t.gold)),
              ),
            ),
            Center(
              child: TextButton.icon(
                onPressed: () async {
                  final s = ctx.read<AppState>();
                  final nav = Navigator.of(ctx);
                  if (s.accounts.length <= 1) {
                    toast(ctx, 'Keep at least one account');
                    return;
                  }
                  final count = s.txs
                      .where((x) =>
                          x.accountId == edit.id || x.toAccountId == edit.id)
                      .length;
                  final ok = await showDialog<bool>(
                    context: ctx,
                    builder: (dctx) => AlertDialog(
                      title: const Text('Delete account?'),
                      content: Text(count == 0
                          ? 'This account has no transactions.'
                          : (count == 1 ? 'This also deletes its 1 transaction. This cannot be undone.' : 'This also deletes its $count transactions. This cannot be undone.')),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(dctx, false),
                            child: const Text('Cancel')),
                        TextButton(
                            onPressed: () => Navigator.pop(dctx, true),
                            child: const Text('Delete',
                                style: TextStyle(color: Pal.expense))),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await s.deleteAccount(edit.id!);
                    nav.pop();
                  }
                },
                icon: const Icon(Icons.delete_outline_rounded,
                    color: Pal.expense, size: 20),
                label: const Text('Delete account',
                    style: TextStyle(color: Pal.expense)),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// "My bank says X": type the real balance and Arthiq records the difference
/// as an adjustment (never counted as income or spending).
Future<void> showAdjustBalance(BuildContext context, Account a) {
  final s = context.read<AppState>();
  final current = s.balanceOf(a);
  final ctrl = TextEditingController(
      text: current == current.roundToDouble()
          ? current.toInt().toString()
          : current.toStringAsFixed(2));
  return showAuSheet<void>(
    context,
    title: 'Adjust balance',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final t = ctx.t;
        final target = double.tryParse(ctrl.text.trim());
        final diff = target == null ? null : target - current;
        final cur = a.currency;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${a.name}: ${s.moneyIn(current, cur)}',
                style: TextStyle(color: t.muted)),
            const SizedBox(height: 14),
            TextField(
              controller: ctrl,
              autofocus: true,
              onChanged: (_) => setS(() {}),
              keyboardType: const TextInputType.numberWithOptions(
                  decimal: true, signed: true),
              decoration: InputDecoration(hintText: tr('Balance your bank shows')),
            ),
            const SizedBox(height: 12),
            Text(
              diff == null || diff.abs() < 0.005
                  ? tr('No change yet')
                  : '${diff > 0 ? '+' : '-'}${s.moneyIn(diff.abs(), cur)} ${tr('will be recorded as an adjustment')}',
              style: TextStyle(color: t.muted, fontSize: 13),
            ),
            const SizedBox(height: 4),
            Text(
              tr('Adjustments appear in Activity and are not counted as income or spending.'),
              style: TextStyle(color: t.muted, fontSize: 12.5),
            ),
            const SizedBox(height: 22),
            GoldButton(
              label: 'Update balance',
              onTap: () async {
                if (target == null) {
                  toast(ctx, 'Enter a number');
                  return;
                }
                final nav = Navigator.of(ctx);
                await s.adjustBalance(a, target);
                nav.pop();
              },
            ),
          ],
        );
      },
    ),
  );
}
