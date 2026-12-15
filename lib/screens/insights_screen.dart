import '../l10n/strings.dart';
import 'more_screen.dart';
import 'package:fl_chart/fl_chart.dart';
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

class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month);
  int touched = -1;

  bool get _isCurrent {
    final n = DateTime.now();
    return month.year == n.year && month.month == n.month;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;

    final income = s.total(TxType.income, month);
    final expense = s.total(TxType.expense, month);
    final saved = income - expense;
    final rate = income > 0 ? saved / income : 0.0;
    // Savings only count once the last working day has come: until pay day the
    // month would always look overspent.
    final savingsReady = s.savingsReady(month);

    final by = s.spentByCategory(month).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final elapsed = _isCurrent ? DateTime.now().day : days;
    final prev = DateTime(month.year, month.month - 1);
    final prevExpense = s.total(TxType.expense, prev);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 130),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 0),
            child: Row(
              children: [
                Expanded(child: Text(tr('Insights'), style: AppText.display(30))),
                const MoreButton(),
              ],
            ),
          ),
          MonthSwitcher(
            month: month,
            onChanged: (m) => setState(() {
              month = m;
              touched = -1;
            }),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                  child: _Stat('Income', s.money(income, compact: true),
                      Pal.income, Icons.south_west_rounded)),
              const SizedBox(width: 10),
              Expanded(
                  child: _Stat('Spent', s.money(expense, compact: true),
                      Pal.expense, Icons.north_east_rounded)),
              const SizedBox(width: 10),
              Expanded(
                  child: _Stat(
                      'Saved',
                      savingsReady && income > 0 ? Fmt.percent(rate) : '–',
                      rate >= 0 ? t.gold : t.muted,
                      Icons.savings_rounded)),
            ],
          ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.06),
          if (!savingsReady)
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
              child: Text(
                  'Savings appear after the last working day of the month.',
                  style: TextStyle(color: t.muted, fontSize: 12.5)),
            ),
          const SizedBox(height: 14),
          _card(
            context,
            title: 'Where it went',
            child: by.isEmpty
                ? const EmptyState(
                    icon: Icons.donut_large_rounded,
                    title: 'No spending yet',
                    subtitle: 'Add expenses and your breakdown appears here.',
                  )
                : _donut(context, s, by, expense),
          ).animate().fadeIn(delay: 100.ms, duration: 450.ms).slideY(begin: 0.06),
          const SizedBox(height: 14),
          _card(
            context,
            title: 'Income vs spending',
            subtitle: 'Last 6 months',
            child: _bars(context, s),
          ).animate().fadeIn(delay: 180.ms, duration: 450.ms).slideY(begin: 0.06),
          const SizedBox(height: 14),
          _card(
            context,
            title: 'Spending pace',
            subtitle: 'Cumulative this month',
            child: _line(context, s, days, elapsed),
          ).animate().fadeIn(delay: 260.ms, duration: 450.ms).slideY(begin: 0.06),
          if (expense > 0) ...[
            const SectionHeader('Highlights'),
            _highlights(context, s,
                by: by,
                expense: expense,
                elapsed: elapsed,
                prevExpense: prevExpense),
          ],
        ],
      ),
    );
  }

  Widget _card(BuildContext context,
      {required String title, String? subtitle, required Widget child}) {
    final t = context.t;
    return AuCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.display(19)),
          if (subtitle != null) ...[
            const SizedBox(height: 3),
            Text(subtitle, style: TextStyle(color: t.muted, fontSize: 12.5)),
          ],
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }

  // ───────────── donut ─────────────

  Widget _donut(BuildContext context, AppState s,
      List<MapEntry<int, double>> by, double total) {
    final t = context.t;
    Color colorOf(int id) => s.cat(id)?.colorValue ?? t.muted;
    String nameOf(int id) => s.cat(id)?.name ?? 'Uncategorised';

    final sel = (touched >= 0 && touched < by.length) ? by[touched] : null;

    return Column(
      children: [
        SizedBox(
          height: 220,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 3,
                  centerSpaceRadius: 74,
                  startDegreeOffset: -90,
                  pieTouchData: PieTouchData(
                    touchCallback: (event, resp) {
                      final i = resp?.touchedSection?.touchedSectionIndex ?? -1;
                      setState(() => touched =
                          event.isInterestedForInteractions ? i : -1);
                    },
                  ),
                  sections: [
                    for (var i = 0; i < by.length; i++)
                      PieChartSectionData(
                        value: by[i].value,
                        color: colorOf(by[i].key),
                        radius: touched == i ? 36 : 28,
                        showTitle: false,
                      ),
                  ],
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    sel == null ? 'SPENT' : tr(nameOf(sel.key)).toUpperCase(),
                    style: TextStyle(
                        color: t.muted,
                        fontSize: 11,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    s.money(sel?.value ?? total, compact: true),
                    style: AppText.display(26),
                  ),
                  if (sel != null)
                    Text(Fmt.percent(sel.value / total),
                        style: TextStyle(color: t.muted, fontSize: 12.5)),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        for (var i = 0; i < by.length; i++)
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _drill(context, s, by[i].key),
            child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                      color: colorOf(by[i].key), shape: BoxShape.circle),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(nameOf(by[i].key),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                ),
                Text(Fmt.percent(by[i].value / total),
                    style: TextStyle(color: t.muted, fontSize: 12.5)),
                const SizedBox(width: 14),
                SizedBox(
                  width: 84,
                  child: Text(s.money(by[i].value),
                      textAlign: TextAlign.right,
                      style: AppText.display(15)),
                ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, size: 18, color: t.muted),
              ],
            ),
          ),
          ),
      ],
    );
  }

  /// Every expense in one category for the month on screen.
  void _drill(BuildContext context, AppState s, int catId) {
    final id = catId < 0 ? null : catId;
    final list = s.inMonth(month)
        .where((x) => x.type == TxType.expense && x.categoryId == id)
        .toList();
    showAuSheet<void>(
      context,
      title: s.cat(id)?.name ?? 'Uncategorised',
      builder: (ctx) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
              '${list.length == 1 ? '1 transaction' : '${list.length} transactions'} · ${s.money(list.fold(0.0, (a, x) => a + x.amount))}',
              style: TextStyle(color: ctx.t.muted)),
          const SizedBox(height: 14),
          for (final x in list) TxTile(tx: x),
        ],
      ),
    );
  }

  // ───────────── bars ─────────────

  Widget _bars(BuildContext context, AppState s) {
    final t = context.t;
    final pts = s.monthly(6);
    var maxY = 0.0;
    for (final p in pts) {
      if (p.income > maxY) maxY = p.income;
      if (p.expense > maxY) maxY = p.expense;
    }
    if (maxY <= 0) maxY = 1;
    maxY *= 1.18;

    return Column(
      children: [
        SizedBox(
          height: 190,
          child: BarChart(
            BarChartData(
              maxY: maxY,
              alignment: BarChartAlignment.spaceAround,
              borderData: FlBorderData(show: false),
              gridData: FlGridData(
                show: true,
                drawVerticalLine: false,
                horizontalInterval: maxY / 4,
                getDrawingHorizontalLine: (_) =>
                    FlLine(color: t.line, strokeWidth: 1, dashArray: [4, 4]),
              ),
              titlesData: FlTitlesData(
                leftTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                topTitles: const AxisTitles(),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 28,
                    getTitlesWidget: (v, meta) {
                      final i = v.toInt();
                      if (i < 0 || i >= pts.length) return const SizedBox();
                      return SideTitleWidget(
                        meta: meta,
                        child: Text(Fmt.monthShort(pts[i].month),
                            style: TextStyle(color: t.muted, fontSize: 11.5)),
                      );
                    },
                  ),
                ),
              ),
              barTouchData: BarTouchData(
                touchTooltipData: BarTouchTooltipData(
                  getTooltipColor: (_) => t.surface2,
                  getTooltipItem: (group, gi, rod, ri) => BarTooltipItem(
                    s.money(rod.toY, compact: true),
                    TextStyle(
                        color: ri == 0 ? Pal.income : Pal.expense,
                        fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < pts.length; i++)
                  BarChartGroupData(
                    x: i,
                    barsSpace: 5,
                    barRods: [
                      BarChartRodData(
                        toY: pts[i].income,
                        width: 11,
                        color: Pal.income,
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6)),
                      ),
                      BarChartRodData(
                        toY: pts[i].expense,
                        width: 11,
                        color: Pal.expense,
                        borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(6)),
                      ),
                    ],
                  ),
              ],
            ),
            duration: const Duration(milliseconds: 600),
            curve: Curves.easeOutCubic,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _legend('Income', Pal.income),
            const SizedBox(width: 20),
            _legend('Spent', Pal.expense),
          ],
        ),
      ],
    );
  }

  Widget _legend(String label, Color c) => Row(
        children: [
          Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 7),
          Text(label, style: const TextStyle(fontSize: 12.5)),
        ],
      );

  // ───────────── cumulative line ─────────────

  Widget _line(BuildContext context, AppState s, int days, int elapsed) {
    final t = context.t;
    final daily = s.dailySpend(month);
    final spots = <FlSpot>[const FlSpot(0, 0)];
    var run = 0.0;
    for (var i = 0; i < elapsed; i++) {
      run += daily[i];
      spots.add(FlSpot(i + 1.0, run));
    }
    if (run <= 0) {
      return const EmptyState(
        icon: Icons.show_chart_rounded,
        title: 'No data yet',
        subtitle: 'Your month-to-date curve will draw itself as you spend.',
      );
    }

    final showForecast = _isCurrent && elapsed >= 3;
    final forecastEnd = run / elapsed * days;
    var maxY = (showForecast ? forecastEnd : run) * 1.15;
    if (maxY <= 0) maxY = 1;

    return SizedBox(
      height: 190,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: days.toDouble(),
          minY: 0,
          maxY: maxY,
          borderData: FlBorderData(show: false),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            horizontalInterval: maxY / 4,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: t.line, strokeWidth: 1, dashArray: [4, 4]),
          ),
          titlesData: FlTitlesData(
            leftTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            topTitles: const AxisTitles(),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 7,
                reservedSize: 26,
                getTitlesWidget: (v, meta) {
                  if (v == 0) return const SizedBox();
                  return SideTitleWidget(
                    meta: meta,
                    child: Text('${v.toInt()}',
                        style: TextStyle(color: t.muted, fontSize: 11.5)),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => t.surface2,
              getTooltipItems: (items) => [
                for (final i in items)
                  LineTooltipItem(
                    s.money(i.y, compact: true),
                    TextStyle(color: t.gold, fontWeight: FontWeight.w700),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              curveSmoothness: 0.22,
              preventCurveOverShooting: true,
              barWidth: 3.2,
              color: t.gold,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    t.gold.withValues(alpha: 0.28),
                    t.gold.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
            if (showForecast)
              LineChartBarData(
                spots: [
                  FlSpot(elapsed.toDouble(), run),
                  FlSpot(days.toDouble(), forecastEnd),
                ],
                barWidth: 2.2,
                color: t.muted,
                dashArray: [6, 5],
                dotData: const FlDotData(show: false),
              ),
          ],
        ),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  // ───────────── highlights ─────────────

  Widget _highlights(
    BuildContext context,
    AppState s, {
    required List<MapEntry<int, double>> by,
    required double expense,
    required int elapsed,
    required double prevExpense,
  }) {
    final t = context.t;
    final top = by.first;
    final topCat = s.cat(top.key)?.name ?? 'Uncategorised';

    TxItem? biggest;
    for (final x in s.inMonth(month)) {
      if (x.type != TxType.expense) continue;
      if (biggest == null || x.amount > biggest.amount) biggest = x;
    }

    final tiles = <_Tile>[
      _Tile(Icons.local_fire_department_rounded, 'Top category',
          '$topCat · ${Fmt.percent(top.value / expense)}', t.gold),
      _Tile(Icons.today_rounded, 'Daily average',
          s.money(expense / elapsed, compact: true), t.gold2),
      if (biggest != null)
        _Tile(
            Icons.bolt_rounded,
            'Biggest expense',
            '${s.money(biggest.amount, compact: true)} · ${biggest.note.isNotEmpty ? biggest.note : (s.cat(biggest.categoryId)?.name ?? 'Expense')}',
            Pal.warn),
      if (prevExpense > 0)
        () {
          final diff = (expense - prevExpense) / prevExpense;
          final up = diff > 0;
          return _Tile(
              up ? Icons.trending_up_rounded : Icons.trending_down_rounded,
              'Vs last month',
              '${up ? '+' : ''}${Fmt.percent(diff)} spending',
              up ? Pal.expense : Pal.income);
        }(),
    ];

    final width = (MediaQuery.sizeOf(context).width - 40 - 12) / 2;
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        for (var i = 0; i < tiles.length; i++)
          SizedBox(
            width: width,
            child: AuCard(
              padding: const EdgeInsets.all(16),
              radius: 22,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(tiles[i].icon, color: tiles[i].color, size: 22),
                  const SizedBox(height: 12),
                  Text(tiles[i].label,
                      style: TextStyle(color: t.muted, fontSize: 12.5)),
                  const SizedBox(height: 4),
                  Text(tiles[i].value,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 14.5)),
                ],
              ),
            ).animate().fadeIn(delay: (320 + i * 70).ms).slideY(begin: 0.08),
          ),
      ],
    );
  }
}

class _Tile {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const _Tile(this.icon, this.label, this.value, this.color);
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.color, this.icon);
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AuCard(
      padding: const EdgeInsets.all(14),
      radius: 20,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 10),
          Text(label, style: TextStyle(color: t.muted, fontSize: 12)),
          const SizedBox(height: 3),
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.display(19)),
        ],
      ),
    );
  }
}
