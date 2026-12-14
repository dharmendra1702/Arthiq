import '../l10n/strings.dart';
import 'more_screen.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter_animate/flutter_animate.dart';
import 'package:provider/provider.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/tx_tile.dart';
import '../widgets/tx.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  TxType? filter;
  String query = '';

  bool _matches(AppState s, TxItem t) {
    if (filter != null && t.type != filter) return false;
    if (query.isEmpty) return true;
    final q = query.toLowerCase();
    return t.note.toLowerCase().contains(q) ||
        (s.cat(t.categoryId)?.name.toLowerCase().contains(q) ?? false) ||
        (s.acc(t.accountId)?.name.toLowerCase().contains(q) ?? false) ||
        t.amount.toString().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final list = s.inMonth(month).where((x) => _matches(s, x)).toList();

    // Flatten into day headers + tiles.
    final rows = <Object>[];
    DateTime? current;
    for (final tx in list) {
      final d = tx.dateTime;
      final day = DateTime(d.year, d.month, d.day);
      if (current != day) {
        current = day;
        final net = list
            .where((x) =>
                x.dateTime.year == d.year &&
                x.dateTime.month == d.month &&
                x.dateTime.day == d.day)
            .fold(0.0, (sum, x) {
          if (x.type == TxType.income) return sum + x.amount;
          if (x.type == TxType.expense) return sum - x.amount;
          return sum;
        });
        rows.add(_DayHeader(day, net));
      }
      rows.add(tx);
    }

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 24, 0),
            child: Row(
              children: [
                Expanded(child: Text(tr('Activity'), style: AppText.display(30))),
                const MoreButton(),
              ],
            ),
          ),
          MonthSwitcher(
              month: month, onChanged: (m) => setState(() => month = m)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: TextField(
              onChanged: (v) => setState(() => query = v.trim()),
              decoration: InputDecoration(
                hintText: tr('Search notes, categories, accounts'),
                prefixIcon: Icon(Icons.search_rounded),
              ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                _f('All', null),
                _f('Expenses', TxType.expense),
                _f('Income', TxType.income),
                _f('Transfers', TxType.transfer),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: rows.isEmpty
                ? ListView(children: const [
                    EmptyState(
                      icon: Icons.search_off_rounded,
                      title: 'Nothing here',
                      subtitle: 'No transactions match this month and filter.',
                    ),
                  ])
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 130),
                    itemCount: rows.length,
                    itemBuilder: (ctx, i) {
                      final r = rows[i];
                      if (r is _DayHeader) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(4, 14, 4, 10),
                          child: Row(
                            children: [
                              Text(Fmt.day(r.day),
                                  style: TextStyle(
                                      color: t.muted,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.4)),
                              const Spacer(),
                              Text(
                                '${r.net >= 0 ? '+' : '-'}${s.money(r.net.abs())}',
                                style: TextStyle(
                                    color: r.net >= 0 ? Pal.income : t.muted,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                        );
                      }
                      return TxTile(tx: r as TxItem);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _f(String label, TxType? v) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: AuChip(
          label: label,
          selected: filter == v,
          onTap: () => setState(() => filter = v),
        ),
      );
}

class _DayHeader {
  final DateTime day;
  final double net;
  const _DayHeader(this.day, this.net);
}
