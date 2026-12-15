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

/// Adding is three calm steps: amount and account, category, then the details
/// (reason, date, time). Editing opens straight on the details, where every
/// part can be changed by tapping it.
class _AddSheetState extends State<_AddSheet> {
  static const _stepAmount = 0, _stepCategory = 1, _stepDetails = 2;

  TxType type = TxType.expense;
  String amount = '0';
  int? accountId;
  int? toAccountId;
  int? categoryId;
  DateTime date = DateTime.now();
  String repeat = 'none';
  final note = TextEditingController();

  int step = _stepAmount;
  bool _forward = true;
  late final bool _startedAtDetails;
  bool _jumped = false; // jumped back from the details to change something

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
    }
    _startedAtDetails = e != null;
    step = e != null ? _stepDetails : _stepAmount;
    note.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    note.dispose();
    super.dispose();
  }

  // ─────────────── navigation between the steps ───────────────

  void _go(int to) {
    FocusScope.of(context).unfocus();
    HapticFeedback.selectionClick();
    setState(() {
      _forward = to > step;
      step = to;
      if (to == _stepDetails) _jumped = false;
    });
  }

  void _jumpTo(int to) {
    _jumped = true;
    _go(to);
  }

  bool get _atRoot =>
      (step == _stepAmount && !_jumped) ||
      (step == _stepDetails && _startedAtDetails);

  void _back() {
    if (step == _stepDetails) {
      if (_startedAtDetails) {
        Navigator.of(context).pop();
      } else {
        _go(type == TxType.transfer ? _stepAmount : _stepCategory);
      }
    } else if (_jumped) {
      _go(_stepDetails);
    } else if (step == _stepCategory) {
      _go(_stepAmount);
    } else {
      Navigator.of(context).pop();
    }
  }

  void _nextFromAmount() {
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
    if (_jumped) {
      _go(_stepDetails);
    } else {
      _go(type == TxType.transfer ? _stepDetails : _stepCategory);
    }
  }

  void _setType(TxType t) {
    final s = context.read<AppState>();
    HapticFeedback.selectionClick();
    setState(() {
      if (t != type) categoryId = null; // categories differ per type
      type = t;
      if (t == TxType.transfer) {
        repeat = 'none'; // transfers cannot repeat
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

  ThemeData _pickerTheme(BuildContext ctx) {
    final t = context.t;
    return Theme.of(ctx).copyWith(
      colorScheme: Theme.of(ctx).colorScheme.copyWith(
            primary: t.gold,
            onPrimary: t.onGold,
            surface: t.surface,
          ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: DateTime(2000),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      builder: (ctx, child) => Theme(data: _pickerTheme(ctx), child: child!),
    );
    if (picked != null) {
      setState(() => date =
          DateTime(picked.year, picked.month, picked.day, date.hour, date.minute));
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(date),
      builder: (ctx, child) => Theme(data: _pickerTheme(ctx), child: child!),
    );
    if (picked != null) {
      setState(() => date = DateTime(
          date.year, date.month, date.day, picked.hour, picked.minute));
    }
  }

  Future<void> _save() async {
    final s = context.read<AppState>();
    final nav = Navigator.of(context);
    final amt = double.tryParse(amount) ?? 0;
    if (amt <= 0) {
      HapticFeedback.heavyImpact();
      toast(context, 'Enter an amount first');
      _jumpTo(_stepAmount);
      return;
    }
    if (accountId == null) {
      toast(context, 'Create an account first');
      return;
    }
    if (type == TxType.transfer &&
        (toAccountId == null || toAccountId == accountId)) {
      toast(context, 'Pick two different accounts');
      _jumpTo(_stepAmount);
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
        TxType.adjust => context.t.gold2,
      };

  // ─────────────────────────── building ───────────────────────────

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    const titles = ['Amount', 'Choose category', 'Details'];
    return PopScope(
      canPop: _atRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
                color: t.line, borderRadius: BorderRadius.circular(4)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 22, 0),
            child: Row(
              children: [
                IconButton(
                  onPressed: _back,
                  icon: Icon(_atRoot
                      ? Icons.close_rounded
                      : Icons.arrow_back_rounded),
                ),
                Expanded(
                  child: Text(titles[step],
                      style: AppText.display(20, color: t.text)),
                ),
                Row(
                  children: [
                    for (var i = 0; i < 3; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.only(left: 5),
                        width: i == step ? 22 : 8,
                        height: 6,
                        decoration: BoxDecoration(
                          color: i <= step ? t.gold : t.line,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              switchInCurve: Curves.easeOutCubic,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: Offset(_forward ? 0.06 : -0.06, 0),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: KeyedSubtree(
                key: ValueKey(step),
                child: switch (step) {
                  _stepAmount => _amountStep(context),
                  _stepCategory => _categoryStep(context),
                  _ => _detailsStep(context),
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Step 1: how much, and from which account.
  Widget _amountStep(BuildContext context) {
    final s = context.watch<AppState>();
    return Column(
      children: [
        const SizedBox(height: 12),
        _TypeToggle(type: type, onChanged: _setType),
        Expanded(
          child: Center(
            child: AnimatedDefaultTextStyle(
              duration: const Duration(milliseconds: 250),
              style: AppText.display(54, color: _typeColor),
              child: Text('${s.currency}$amount'),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Label(type == TxType.transfer ? 'From' : 'Account'),
              _AccountPicker(
                selected: accountId,
                onChanged: (id) => setState(() => accountId = id),
              ),
              if (type == TxType.transfer) ...[
                const SizedBox(height: 12),
                _Label('To'),
                _AccountPicker(
                  selected: toAccountId,
                  exclude: accountId,
                  onChanged: (id) => setState(() => toAccountId = id),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: _Numpad(onKey: _key),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 4, 22, 18),
          child: GoldButton(
            label: _jumped ? 'Done' : 'Next',
            icon: _jumped ? Icons.check_rounded : Icons.arrow_forward_rounded,
            onTap: _nextFromAmount,
          ),
        ),
      ],
    );
  }

  /// Step 2: pick a category with one tap. Skipping leaves it uncategorised.
  Widget _categoryStep(BuildContext context) {
    final s = context.watch<AppState>();
    final cats = s.categoriesFor(type == TxType.income);
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 8),
            child: Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final c in cats)
                  AuChip(
                    label: c.name,
                    icon: iconFor(c.icon),
                    color: c.colorValue,
                    selected: categoryId == c.id,
                    onTap: () {
                      categoryId = c.id;
                      _go(_stepDetails);
                    },
                  ),
                AuChip(
                  label: 'New',
                  icon: Icons.add_rounded,
                  selected: false,
                  onTap: () async {
                    final id = await showCategorySheet(context,
                        isIncome: type == TxType.income);
                    if (id != null) {
                      categoryId = id;
                      _go(_stepDetails);
                    }
                  },
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 6, 22, 18),
          child: Align(
            alignment: Alignment.centerRight,
            child: PressScale(
              onTap: () {
                categoryId = null;
                _go(_stepDetails);
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 26, vertical: 14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: context.t.line),
                ),
                child: const Text('Skip',
                    style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Step 3: reason, date and time. Every part can be changed.
  Widget _detailsStep(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final cat = s.cat(categoryId);
    final from = s.acc(accountId);
    final to = s.acc(toAccountId);
    final nowish = date.difference(DateTime.now()).inMinutes.abs() < 2;

    Widget tile(IconData icon, String label, VoidCallback onTap) => PressScale(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
            decoration: BoxDecoration(
                color: t.surface2, borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                Icon(icon, size: 18, color: t.gold),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
              ],
            ),
          ),
        );

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(22, 12, 22, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Summary: tap any part to change it.
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: t.surface2,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      PressScale(
                        onTap: () => _jumpTo(_stepAmount),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text('${s.currency}$amount',
                                  style: AppText.display(40, color: _typeColor)),
                            ),
                            Icon(Icons.edit_outlined, size: 18, color: t.muted),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          AuChip(
                            label: from?.name ?? '?',
                            icon: iconFor(from?.kind ?? 'cash'),
                            color: from?.colorValue,
                            selected: false,
                            onTap: () => _jumpTo(_stepAmount),
                          ),
                          if (type == TxType.transfer)
                            AuChip(
                              label: to?.name ?? '?',
                              icon: Icons.arrow_forward_rounded,
                              color: to?.colorValue,
                              selected: false,
                              onTap: () => _jumpTo(_stepAmount),
                            )
                          else
                            AuChip(
                              label: cat?.name ?? 'Uncategorised',
                              icon: iconFor(cat?.icon ?? 'other'),
                              color: cat?.colorValue,
                              selected: false,
                              onTap: () => _jumpTo(_stepCategory),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                _Label('Reason'),
                TextField(
                  controller: note,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => FocusScope.of(context).unfocus(),
                  onTapOutside: (_) => FocusScope.of(context).unfocus(),
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    hintText: tr('Add a note (optional)'),
                    prefixIcon: Icon(Icons.notes_rounded),
                  ),
                ),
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
                const SizedBox(height: 20),
                Row(
                  children: [
                    Expanded(child: _Label('Date and time')),
                    if (!nowish)
                      GestureDetector(
                        onTap: () => setState(() => date = DateTime.now()),
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(tr('Now'),
                              style: TextStyle(
                                  color: t.gold, fontWeight: FontWeight.w700)),
                        ),
                      ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                        flex: 3,
                        child: tile(Icons.event_rounded, Fmt.fullDate(date),
                            _pickDate)),
                    const SizedBox(width: 10),
                    Expanded(
                        flex: 2,
                        child: tile(Icons.schedule_rounded, Fmt.time(date),
                            _pickTime)),
                  ],
                ),
                if (!isEdit && type != TxType.transfer) ...[
                  const SizedBox(height: 12),
                  _RepeatPicker(
                    value: repeat,
                    onChanged: (v) => setState(() => repeat = v),
                  ),
                ],
                if (isEdit) ...[
                  const SizedBox(height: 22),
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
          child: GoldButton(
            label: isEdit ? 'Save changes' : 'Save transaction',
            icon: Icons.check_rounded,
            onTap: _save,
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
