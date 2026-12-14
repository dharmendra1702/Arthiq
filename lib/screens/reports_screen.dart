import 'package:flutter/material.dart' hide Text;
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/tx_tile.dart';
import '../widgets/tx.dart';

/// Search every transaction and slice them with filters.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

enum _Range { month, last30, year, all, custom }

class _ReportsScreenState extends State<ReportsScreen> {
  final _q = TextEditingController();
  final _min = TextEditingController();
  final _max = TextEditingController();
  _Range _range = _Range.month;
  DateTimeRange? _custom;
  TxType? _type;
  final _accounts = <int>{};
  final _categories = <int>{};
  bool _showFilters = false;

  @override
  void dispose() {
    _q.dispose();
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  bool _match(AppState s, TxItem x) {
    final now = DateTime.now();
    final d = x.dateTime;
    switch (_range) {
      case _Range.month:
        if (!s.inPeriod(x.date, DateTime(now.year, now.month))) return false;
      case _Range.last30:
        if (d.isBefore(now.subtract(const Duration(days: 30)))) return false;
      case _Range.year:
        if (d.year != now.year) return false;
      case _Range.custom:
        final r = _custom;
        if (r != null &&
            (d.isBefore(r.start) ||
                !d.isBefore(r.end.add(const Duration(days: 1))))) {
          return false;
        }
      case _Range.all:
        break;
    }
    if (_type != null && x.type != _type) return false;
    if (_accounts.isNotEmpty &&
        !_accounts.contains(x.accountId) &&
        !_accounts.contains(x.toAccountId)) {
      return false;
    }
    if (_categories.isNotEmpty && !_categories.contains(x.categoryId)) {
      return false;
    }
    final lo = double.tryParse(_min.text.trim());
    final hi = double.tryParse(_max.text.trim());
    if (lo != null && x.amount < lo) return false;
    if (hi != null && x.amount > hi) return false;
    final q = _q.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      final hay = [
        x.note,
        s.cat(x.categoryId)?.name ?? '',
        s.acc(x.accountId)?.name ?? '',
        x.amount.toString(),
      ].join(' ').toLowerCase();
      if (!hay.contains(q)) return false;
    }
    return true;
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 10),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _custom,
    );
    if (r != null) {
      setState(() {
        _custom = r;
        _range = _Range.custom;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final list = s.txs.where((x) => _match(s, x)).toList();
    var inc = 0.0, exp = 0.0;
    final byCat = <int, double>{};
    for (final x in list) {
      if (x.type == TxType.income) inc += x.amount;
      if (x.type == TxType.expense) {
        exp += x.amount;
        byCat[x.categoryId ?? -1] = (byCat[x.categoryId ?? -1] ?? 0) + x.amount;
      }
    }
    final top = byCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final filtersOn = _accounts.isNotEmpty ||
        _categories.isNotEmpty ||
        _min.text.isNotEmpty ||
        _max.text.isNotEmpty;

    Widget label(String x) => Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 8),
          child: Text(x,
              style: TextStyle(
                  color: t.muted,
                  fontSize: 11,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w700)),
        );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text(tr('Reports & search'), style: AppText.display(24)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: [
          TextField(
            controller: _q,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: tr('Search notes, categories, accounts, amounts'),
              prefixIcon: Icon(Icons.search_rounded, color: t.muted),
              suffixIcon: _q.text.isEmpty
                  ? null
                  : IconButton(
                      onPressed: () => setState(_q.clear),
                      icon: const Icon(Icons.close_rounded)),
            ),
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final r in [
                  [_Range.month, 'This month'],
                  [_Range.last30, 'Last 30 days'],
                  [_Range.year, 'This year'],
                  [_Range.all, 'All time'],
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: AuChip(
                      label: r[1] as String,
                      selected: _range == r[0],
                      onTap: () => setState(() => _range = r[0] as _Range),
                    ),
                  ),
                AuChip(
                  label: _range == _Range.custom && _custom != null
                      ? '${Fmt.day(_custom!.start)} – ${Fmt.day(_custom!.end)}'
                      : 'Custom',
                  icon: Icons.date_range_rounded,
                  selected: _range == _Range.custom,
                  onTap: _pickRange,
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              AuChip(
                  label: 'All',
                  selected: _type == null,
                  onTap: () => setState(() => _type = null)),
              const SizedBox(width: 8),
              AuChip(
                  label: 'Expense',
                  color: Pal.expense,
                  selected: _type == TxType.expense,
                  onTap: () => setState(() => _type = TxType.expense)),
              const SizedBox(width: 8),
              AuChip(
                  label: 'Income',
                  color: Pal.income,
                  selected: _type == TxType.income,
                  onTap: () => setState(() => _type = TxType.income)),
              const SizedBox(width: 8),
              AuChip(
                  label: 'Transfer',
                  selected: _type == TxType.transfer,
                  onTap: () => setState(() => _type = TxType.transfer)),
            ],
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => setState(() => _showFilters = !_showFilters),
              icon: Icon(
                  _showFilters
                      ? Icons.expand_less_rounded
                      : Icons.tune_rounded,
                  size: 18),
              label: Text(filtersOn ? 'More filters (on)' : 'More filters'),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: !_showFilters
                ? const SizedBox(width: double.infinity)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      label('ACCOUNTS'),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final a in s.accounts)
                          AuChip(
                            label: a.name,
                            color: a.colorValue,
                            selected: _accounts.contains(a.id),
                            onTap: () => setState(() {
                              if (!_accounts.remove(a.id)) _accounts.add(a.id!);
                            }),
                          ),
                      ]),
                      label('CATEGORIES'),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final c in s.categories)
                          AuChip(
                            label: c.name,
                            color: c.colorValue,
                            selected: _categories.contains(c.id),
                            onTap: () => setState(() {
                              if (!_categories.remove(c.id)) _categories.add(c.id!);
                            }),
                          ),
                      ]),
                      label('AMOUNT'),
                      Row(children: [
                        Expanded(
                          child: TextField(
                            controller: _min,
                            onChanged: (_) => setState(() {}),
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(hintText: tr('Min')),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _max,
                            onChanged: (_) => setState(() {}),
                            keyboardType: const TextInputType.numberWithOptions(
                                decimal: true),
                            decoration: InputDecoration(hintText: tr('Max')),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => setState(() {
                            _accounts.clear();
                            _categories.clear();
                            _min.clear();
                            _max.clear();
                          }),
                          child: const Text('Clear filters'),
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 6),
          AuCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                        child: _Sum('Income', s.incomeMoney(inc), Pal.income)),
                    Expanded(
                        child: _Sum('Spent', s.money(exp), Pal.expense)),
                    Expanded(
                        child: _Sum('Net', s.money(inc - exp), t.gold)),
                  ],
                ),
                if (top.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  for (final e in top.take(5))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 9),
                      child: _Bar(
                        name: s.cat(e.key)?.name ?? 'Uncategorised',
                        color: s.cat(e.key)?.colorValue ?? t.muted,
                        share: exp <= 0 ? 0 : e.value / exp,
                        amount: s.money(e.value, compact: true),
                      ),
                    ),
                ],
              ],
            ),
          ),
          label(list.length == 1 ? '1 TRANSACTION' : '${list.length} TRANSACTIONS'),
          if (list.isEmpty)
            const EmptyState(
              icon: Icons.search_off_rounded,
              title: 'Nothing found',
              subtitle: 'Try a different word or loosen the filters.',
            )
          else
            for (final x in list.take(200)) TxTile(tx: x),
        ],
      ),
    );
  }
}

class _Sum extends StatelessWidget {
  const _Sum(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: t.muted, fontSize: 12)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: AppText.display(19, color: color)),
        ),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  const _Bar(
      {required this.name,
      required this.color,
      required this.share,
      required this.amount});
  final String name;
  final Color color;
  final double share;
  final String amount;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Column(
      children: [
        Row(children: [
          Expanded(child: Text(name, style: const TextStyle(fontSize: 13.5))),
          Text(amount, style: TextStyle(color: t.muted, fontSize: 12.5)),
        ]),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: share.clamp(0.0, 1.0)),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
            builder: (_, v, __) => LinearProgressIndicator(
              value: v,
              minHeight: 6,
              backgroundColor: t.surface2,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
        ),
      ],
    );
  }
}
