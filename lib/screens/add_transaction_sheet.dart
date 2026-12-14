import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/tx.dart';

/// [edit] changes an existing transaction. [prefill] starts a new one with
/// values filled in; with [pending] it also resolves that SMS detection.
Future<void> showAddTransaction(
  BuildContext context, {
  TxItem? edit,
  TxItem? prefill,
  PendingTx? pending,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(ctx).height * 0.94,
        child: _AddSheet(edit: edit, prefill: prefill, pending: pending),
      ),
    ),
  );
}

class _AddSheet extends StatefulWidget {
  const _AddSheet({this.edit, this.prefill, this.pending});
  final TxItem? edit;
  final TxItem? prefill;
  final PendingTx? pending;

  @override
  State<_AddSheet> createState() => _AddSheetState();
}

class _AddSheetState extends State<_AddSheet> {
  TxType type = TxType.expense;
  String amount = '0';
  int? accountId;
  int? toAccountId;
  int? categoryId;
  DateTime date = DateTime.now();
  String repeat = 'none';
  final note = TextEditingController();
  final noteFocus = FocusNode();

  bool get isEdit => widget.edit != null;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    final e = widget.edit ?? widget.prefill;
    if (e != null) {
      type = e.type;
      amount = e.amount == e.amount.roundToDouble()
          ? e.amount.toInt().toString()
          : e.amount.toString();
      accountId = e.accountId;
      toAccountId = e.toAccountId;
      categoryId = e.categoryId;
      date = e.dateTime;
      note.text = e.note;
    } else {
      accountId = s.accounts.isNotEmpty ? s.accounts.first.id : null;
      categoryId = _firstCategory(s, TxType.expense);
    }
    noteFocus.addListener(() => setState(() {}));
    note.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    note.dispose();
    noteFocus.dispose();
    super.dispose();
  }

  int? _firstCategory(AppState s, TxType t) {
    if (t == TxType.transfer) return null;
    final list = s.categoriesFor(t == TxType.income);
    return list.isEmpty ? null : list.first.id;
  }

  void _setType(TxType t) {
    final s = context.read<AppState>();
    HapticFeedback.selectionClick();
    setState(() {
      type = t;
      if (t == TxType.transfer) repeat = 'none'; // transfers cannot repeat
      categoryId = _firstCategory(s, t);
      if (t == TxType.transfer) {
        toAccountId ??= s.accounts
            .where((a) => a.id != accountId)
            .map((a) => a.id)
            .firstOrNull;
      }
    });
  }

  void _key(String k) {
    HapticFeedback.selectionClick();
    setState(() {
      if (k == '<') {
        amount = amount.length <= 1 ? '0' : amount.substring(0, amount.length - 1);
      } else if (k == '.') {
        if (!amount.contains('.')) amount += '.';
      } else {
        final dot = amount.indexOf('.');
        if (dot >= 0 && amount.length - dot > 2) return;
        if (dot < 0 && amount.length >= 9) return;
        amount = amount == '0' ? k : amount + k;
      }
    });
  }

  Future<void> _pickDate() async {
    final t = context.t;
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: Theme.of(ctx).colorScheme.copyWith(
                primary: t.gold,
                onPrimary: t.onGold,
                surface: t.surface,
              ),
        ),
        child: child!,
      ),
    );
    if (picked != null) {
      final now = DateTime.now();
      setState(() =>
          date = DateTime(picked.year, picked.month, picked.day, now.hour, now.minute));
    }
  }

  Future<void> _save() async {
    final s = context.read<AppState>();
    final nav = Navigator.of(context);
    final amt = double.tryParse(amount) ?? 0;
    if (amt <= 0) {
      HapticFeedback.heavyImpact();
      toast(context, 'Enter an amount first');
      return;
    }
    if (accountId == null) {
      toast(context, 'Create an account first');
      return;
    }
    if (type == TxType.transfer &&
        (toAccountId == null || toAccountId == accountId)) {
      toast(context, 'Pick two different accounts');
      return;
    }
    final tx = TxItem(
      id: widget.edit?.id,
      type: type,
      amount: amt,
      accountId: accountId!,
      toAccountId: type == TxType.transfer ? toAccountId : null,
      categoryId: type == TxType.transfer ? null : categoryId,
      note: note.text.trim(),
      date: date.millisecondsSinceEpoch,
      fromSms: widget.pending != null || (widget.edit?.fromSms ?? false),
    );
    HapticFeedback.mediumImpact();
    if (isEdit) {
      await s.updateTx(tx);
    } else {
      await s.addTx(tx);
      if (widget.pending != null) {
        await s.finishPending(widget.pending!, tx);
      }
      if (repeat != 'none' && type != TxType.transfer) {
        await s.addRecurring(Recurring(
          type: type,
          amount: amt,
          accountId: accountId!,
          categoryId: tx.categoryId,
          note: tx.note,
          every: repeat,
          next: AppState.nextDate(date, repeat).millisecondsSinceEpoch,
        ));
      }
    }
    nav.pop();
  }

  Future<void> _confirmDelete() async {
    final s = context.read<AppState>();
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    if (s.confirmDelete) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete transaction?'),
          content: const Text('You can undo this right after.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            TextButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Delete')),
          ],
        ),
      );
      if (ok != true) return;
    }
    final removed = await s.deleteTx(widget.edit!);
    nav.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: const Text('Transaction deleted'),
        action: SnackBarAction(
            label: tr('UNDO'), onPressed: () => s.restoreTx(removed)),
      ));
  }

  Color get _typeColor => switch (type) {
        TxType.expense => Pal.expense,
        TxType.income => Pal.income,
        TxType.transfer => context.t.gold2,
      };

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final cats = s.categoriesFor(type == TxType.income);
    // Use the real keyboard state: after the keyboard is dismissed with Back
    // the note field keeps focus, which used to hide the number pad for good.
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Column(
      children: [
        const SizedBox(height: 10),
        Container(
          width: 40,
          height: 4,
          decoration:
              BoxDecoration(color: t.line, borderRadius: BorderRadius.circular(4)),
        ),
        const SizedBox(height: 14),
        _TypeToggle(type: type, onChanged: _setType),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => FocusScope.of(context).unfocus(),
                  child: Center(
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 250),
                      style: AppText.display(52, color: _typeColor),
                      child: Text('${s.currency}$amount'),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                if (type != TxType.transfer) ...[
                  _Label('Category'),
                  SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final c in cats)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: AuChip(
                              label: c.name,
                              icon: iconFor(c.icon),
                              color: c.colorValue,
                              selected: categoryId == c.id,
                              onTap: () => setState(() => categoryId = c.id),
                            ),
                          ),
                        AuChip(
                          label: 'New',
                          icon: Icons.add_rounded,
                          selected: false,
                          onTap: () async {
                            final id = await showCategorySheet(context,
                                isIncome: type == TxType.income);
                            if (id != null) setState(() => categoryId = id);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
                _Label(type == TxType.transfer ? 'From' : 'Account'),
                _AccountPicker(
                  selected: accountId,
                  onChanged: (id) => setState(() => accountId = id),
                ),
                if (type == TxType.transfer) ...[
                  const SizedBox(height: 18),
                  _Label('To'),
                  _AccountPicker(
                    selected: toAccountId,
                    exclude: accountId,
                    onChanged: (id) => setState(() => toAccountId = id),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: PressScale(
                        onTap: _pickDate,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 15),
                          decoration: BoxDecoration(
                              color: t.surface2,
                              borderRadius: BorderRadius.circular(16)),
                          child: Row(
                            children: [
                              Icon(Icons.event_rounded, size: 18, color: t.gold),
                              const SizedBox(width: 10),
                              Text(Fmt.day(date),
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600)),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (!isEdit && type != TxType.transfer) ...[
                      const SizedBox(width: 10),
                      Expanded(child: _RepeatPicker(
                        value: repeat,
                        onChanged: (v) => setState(() => repeat = v),
                      )),
                    ],
                  ],
                ),
                const SizedBox(height: 12),
                _ReasonHints(
                  type: type,
                  categoryId: categoryId,
                  typed: note.text,
                  onPick: (h) {
                    note.text = h.note;
                    note.selection =
                        TextSelection.collapsed(offset: note.text.length);
                    setState(() {});
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: note,
                  focusNode: noteFocus,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                  onTapOutside: (_) => FocusScope.of(context).unfocus(),
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: tr('Add a note (optional)'),
                    prefixIcon: Icon(Icons.notes_rounded),
                  ),
                ),
                if (isEdit) ...[
                  const SizedBox(height: 18),
                  PressScale(
                    onTap: _confirmDelete,
                    child: Container(
                      height: 48,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Pal.expense.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.delete_outline_rounded,
                              size: 19, color: Pal.expense),
                          SizedBox(width: 8),
                          Text('Delete this transaction',
                              style: TextStyle(
                                  color: Pal.expense,
                                  fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 18),
          child: Column(
            children: [
              if (!keyboardOpen) ...[
                _Numpad(onKey: _key),
                const SizedBox(height: 10),
              ],
              GoldButton(
                label: isEdit ? 'Save changes' : 'Save transaction',
                icon: Icons.check_rounded,
                onTap: _save,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 2),
        child: Text(tr(text).toUpperCase(),
            style: TextStyle(
                color: context.t.muted,
                fontSize: 11.5,
                letterSpacing: 1.4,
                fontWeight: FontWeight.w700)),
      );
}

class _TypeToggle extends StatelessWidget {
  const _TypeToggle({required this.type, required this.onChanged});
  final TxType type;
  final ValueChanged<TxType> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    const labels = ['Expense', 'Income', 'Transfer'];
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 22),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
          color: t.surface2, borderRadius: BorderRadius.circular(18)),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOutCubic,
            alignment: Alignment(-1 + type.index * 1.0, 0),
            child: FractionallySizedBox(
              widthFactor: 1 / 3,
              child: Container(
                height: 42,
                decoration: BoxDecoration(
                  color: t.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: t.gold.withValues(alpha: 0.5)),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final ty in TxType.values)
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onChanged(ty),
                    child: SizedBox(
                      height: 42,
                      child: Center(
                        child: Text(
                          labels[ty.index],
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: type == ty ? t.text : t.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccountPicker extends StatelessWidget {
  const _AccountPicker(
      {required this.selected, required this.onChanged, this.exclude});
  final int? selected;
  final int? exclude;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final list = s.accounts.where((a) => a.id != exclude).toList();
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final a in list)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: AuChip(
                label: a.name,
                icon: iconFor(a.kind),
                color: a.colorValue,
                selected: selected == a.id,
                onTap: () => onChanged(a.id!),
              ),
            ),
        ],
      ),
    );
  }
}

class _RepeatPicker extends StatelessWidget {
  const _RepeatPicker({required this.value, required this.onChanged});
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    const labels = {
      'none': 'Once',
      'daily': 'Daily',
      'weekly': 'Weekly',
      'monthly': 'Monthly',
    };
    return PopupMenuButton<String>(
      onSelected: onChanged,
      color: t.surface2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      itemBuilder: (_) => [
        for (final e in labels.entries)
          PopupMenuItem(value: e.key, child: Text(e.value)),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
        decoration: BoxDecoration(
            color: t.surface2, borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            Icon(Icons.autorenew_rounded, size: 18, color: t.gold),
            const SizedBox(width: 10),
            Text(labels[value]!,
                style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}

class _Numpad extends StatelessWidget {
  const _Numpad({required this.onKey});
  final ValueChanged<String> onKey;

  @override
  Widget build(BuildContext context) {
    const rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['.', '0', '<'],
    ];
    return Column(
      children: [
        for (final r in rows)
          Row(
            children: [
              for (final k in r)
                Expanded(
                  child: PressScale(
                    onTap: () => onKey(k),
                    child: SizedBox(
                      height: 52,
                      child: Center(
                        child: k == '<'
                            ? const Icon(Icons.backspace_outlined, size: 22)
                            : Text(k, style: AppText.display(26, w: FontWeight.w500)),
                      ),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

/// Create a custom category. Returns the new category id.
Future<int?> showCategorySheet(BuildContext context, {required bool isIncome}) {
  final name = TextEditingController();
  var icon = 'other';
  var color = Pal.swatches.first;
  return showAuSheet<int>(
    context,
    title: isIncome ? 'New income category' : 'New category',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final t = ctx.t;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(hintText: tr('Category name')),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final k in kCategoryIconChoices)
                  GestureDetector(
                    onTap: () => setS(() => icon = k),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: icon == k
                            ? Color(color).withValues(alpha: 0.18)
                            : t.surface2,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                            color: icon == k ? Color(color) : Colors.transparent,
                            width: 1.3),
                      ),
                      child: Icon(iconFor(k),
                          size: 22, color: icon == k ? Color(color) : t.muted),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            SwatchRow(selected: color, onChanged: (c) => setS(() => color = c)),
            const SizedBox(height: 24),
            GoldButton(
              label: 'Add category',
              onTap: () async {
                final n = name.text.trim();
                if (n.isEmpty) {
                  toast(ctx, 'Give it a name');
                  return;
                }
                final nav = Navigator.of(ctx);
                final id = await ctx.read<AppState>().saveCategory(Category(
                    name: n, icon: icon, color: color, isIncome: isIncome));
                nav.pop(id);
              },
            ),
          ],
        );
      },
    ),
  );
}


/// "Used before" chips: notes you entered earlier for this category.
/// Tapping one fills the note only, never the amount.
class _ReasonHints extends StatelessWidget {
  const _ReasonHints({
    required this.type,
    required this.categoryId,
    required this.typed,
    required this.onPick,
  });
  final TxType type;
  final int? categoryId;
  final String typed;
  final ValueChanged<ReasonHint> onPick;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final hints = s.reasonHints(type, categoryId: categoryId, typed: typed);
    // Hide when the box already holds exactly one suggestion.
    if (hints.isEmpty ||
        (hints.length == 1 &&
            hints.first.note.toLowerCase() == typed.trim().toLowerCase())) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.history_rounded, size: 15, color: t.muted),
              const SizedBox(width: 6),
              Text('Used before',
                  style: AppText.hand(19, color: t.muted, w: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final h in hints)
                PressScale(
                  onTap: () => onPick(h),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: t.surface2,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: t.line),
                    ),
                    child: Text(h.note,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600, fontSize: 13.5)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
