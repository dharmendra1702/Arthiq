import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../models/models.dart';
import '../services/prices.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import 'more_screen.dart';
import '../widgets/tx.dart';

IconData _assetIcon(String kind) => switch (kind) {
      'gold' => Icons.workspace_premium_rounded,
      'silver' => Icons.diamond_outlined,
      'stocks' => Icons.show_chart_rounded,
      'mutual' => Icons.pie_chart_rounded,
      'fd' => Icons.account_balance_rounded,
      'retire' => Icons.elderly_rounded,
      'property' => Icons.home_work_rounded,
      'vehicle' => Icons.directions_car_rounded,
      'crypto' => Icons.currency_bitcoin_rounded,
      'cash' => Icons.payments_rounded,
      _ => Icons.category_rounded,
    };

/// Assets and net worth: what you own, what it is worth now, and how it has
/// moved since you bought it.
class AssetsScreen extends StatefulWidget {
  const AssetsScreen({super.key});
  @override
  State<AssetsScreen> createState() => _AssetsScreenState();
}

class _AssetsScreenState extends State<AssetsScreen>
    with WidgetsBindingObserver {
  bool refreshing = false;
  int touched = -1;

  // Live gold and silver, per gram in your main currency.
  double? goldG;
  double? silverG;
  DateTime? liveAt;
  bool liveBusy = false;
  bool liveFailed = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _live());
    // Keeps prices moving while this screen is open and the app is in front.
    _timer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (WidgetsBinding.instance.lifecycleState ==
              AppLifecycleState.resumed &&
          TickerMode.of(context)) {
        _live(quiet: true);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _live(quiet: true);
  }

  Future<void> _live({bool quiet = false, bool force = false}) async {
    if (liveBusy || !mounted) return;
    final s = context.read<AppState>();
    if (!quiet) setState(() => liveBusy = true);
    final g = await PriceService.metalPerGram('GOLD', s.currency, force: force);
    final v = await PriceService.metalPerGram('SILVER', s.currency, force: force);
    if (!mounted) return;
    setState(() {
      liveBusy = false;
      if (g != null && v != null) {
        goldG = g;
        silverG = v;
        liveAt = DateTime.now();
        liveFailed = false;
      } else {
        liveFailed = true;
      }
    });
    // Assets that follow a price update themselves.
    if (g != null && s.assets.any((a) => a.symbol.trim().isNotEmpty && a.quantity > 0)) {
      unawaited(s.refreshPrices());
    }
  }

  Future<void> _refresh() async {
    final s = context.read<AppState>();
    setState(() => refreshing = true);
    final n = await s.refreshPrices();
    if (!mounted) return;
    setState(() => refreshing = false);
    toast(
        context,
        n > 0
            ? (n == 1 ? 'Updated 1 asset' : 'Updated $n assets')
            : 'No prices came back. Check your internet and the symbols.');
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final cur = s.currency;
    final hide = s.hideBalance;
    String m(double v) => hide ? '••••' : Fmt.money(v, cur);

    final byKind = <String, double>{};
    for (final a in s.assets) {
      byKind[a.kind] = (byKind[a.kind] ?? 0) + a.value;
    }
    final kinds = byKind.keys.toList()
      ..sort((a, b) => byKind[b]!.compareTo(byKind[a]!));
    final colors = [
      t.gold,
      t.hi,
      t.gold2,
      t.gold3,
      Pal.income,
      const Color(0xFF6C9BD2),
      const Color(0xFFD98BB0),
      const Color(0xFF9B8AE0),
    ];
    final gain = s.assetsValue - s.assetsInvested;
    final hasSymbols =
        s.assets.any((a) => a.symbol.trim().isNotEmpty && a.quantity > 0);

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 140),
        children: [
          Row(
            children: [
              Expanded(child: Text(tr('Assets'), style: AppText.display(32))),
              const MoreButton(),
            ],
          ),
          Text(tr('What you own, and what it is worth'),
              style: AppText.hand(21, color: t.muted)),
          const SizedBox(height: 16),
          _LivePrices(
            gold: goldG,
            silver: silverG,
            at: liveAt,
            busy: liveBusy,
            failed: liveFailed,
            currency: cur,
            onRefresh: () => _live(force: true),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              gradient: t.heroGrad,
              borderRadius: BorderRadius.circular(28),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('NET WORTH',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.72),
                        fontSize: 11.5,
                        letterSpacing: 1.6,
                        fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                hide
                    ? Text('••••••', style: AppText.display(38, color: Colors.white))
                    : AnimatedAmount(
                        value: s.netWorth,
                        format: (v) => Fmt.money(v, cur),
                        style: AppText.display(38, color: Colors.white),
                      ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    _Mini('Accounts', m(s.totalBalance)),
                    _Mini('Assets', m(s.assetsValue)),
                    _Mini('Loans', m(s.owedToMe - s.iOwe)),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: GoldButton(
                  label: 'Add asset',
                  icon: Icons.add_rounded,
                  onTap: () => showAssetSheet(context),
                ),
              ),
              if (hasSymbols) ...[
                const SizedBox(width: 10),
                PressScale(
                  onTap: refreshing ? () {} : _refresh,
                  child: Container(
                    height: 54,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: t.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: t.line),
                    ),
                    child: Row(
                      children: [
                        refreshing
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.2, color: t.gold))
                            : Icon(Icons.refresh_rounded, color: t.gold),
                        const SizedBox(width: 8),
                        const Text('Prices',
                            style: TextStyle(fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (s.assets.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 30),
              child: EmptyState(
                icon: Icons.workspace_premium_rounded,
                title: 'No assets yet',
                subtitle:
                    'Add gold, shares, deposits, property or a vehicle to see your full net worth.',
              ),
            )
          else ...[
            const SectionHeader('Where your wealth sits'),
            AuCard(
              child: Row(
                children: [
                  SizedBox(
                    width: 150,
                    height: 150,
                    child: PieChart(
                      PieChartData(
                        sectionsSpace: 3,
                        centerSpaceRadius: 42,
                        pieTouchData: PieTouchData(
                          touchCallback: (e, r) => setState(() => touched =
                              r?.touchedSection?.touchedSectionIndex ?? -1),
                        ),
                        sections: [
                          for (var i = 0; i < kinds.length; i++)
                            PieChartSectionData(
                              value: byKind[kinds[i]]!,
                              color: colors[i % colors.length],
                              radius: touched == i ? 30 : 24,
                              showTitle: false,
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      children: [
                        for (var i = 0; i < kinds.length; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                        color: colors[i % colors.length],
                                        shape: BoxShape.circle)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(kAssetKinds[kinds[i]] ?? 'Other',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 13)),
                                ),
                                Text(
                                    Fmt.percent(s.assetsValue <= 0
                                        ? 0
                                        : byKind[kinds[i]]! / s.assetsValue),
                                    style: TextStyle(
                                        color: t.muted,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            AuCard(
              child: Row(
                children: [
                  _Mini('Invested', m(s.assetsInvested), light: false),
                  _Mini('Worth now', m(s.assetsValue), light: false),
                  _Mini('Gain', hide ? '••••' : '${gain >= 0 ? '+' : ''}${Fmt.money(gain, cur)}',
                      light: false, color: gain >= 0 ? Pal.income : Pal.expense),
                ],
              ),
            ),
            const SectionHeader('Your assets'),
            for (final a in s.assets)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _AssetTile(asset: a, hide: hide),
              ),
          ],
        ],
      ),
    );
  }
}

/// Live gold and silver. Refreshes every minute while the screen is open.
class _LivePrices extends StatelessWidget {
  const _LivePrices({
    required this.gold,
    required this.silver,
    required this.at,
    required this.busy,
    required this.failed,
    required this.currency,
    required this.onRefresh,
  });
  final double? gold;
  final double? silver;
  final DateTime? at;
  final bool busy;
  final bool failed;
  final String currency;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    String m(double? v) => v == null ? '…' : Fmt.money(v, currency);
    String clock(DateTime d) =>
        '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    Widget tile(String title, IconData icon, double? perGram, String bigLabel,
        double bigMul) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: t.surface2,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(icon, size: 17, color: t.hi),
                  const SizedBox(width: 6),
                  Text(title,
                      style: TextStyle(
                          color: t.muted,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 8),
              Text(m(perGram), style: AppText.display(19)),
              Text(tr('per gram'),
                  style: TextStyle(color: t.muted, fontSize: 11.5)),
              const SizedBox(height: 6),
              Text(
                  perGram == null ? '' : '$bigLabel ${Fmt.money(perGram * bigMul, currency)}',
                  style: TextStyle(
                      color: t.text.withValues(alpha: 0.8),
                      fontSize: 12,
                      fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      );
    }

    return AuCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: failed ? Pal.expense : Pal.income,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    failed && at == null
                        ? tr('Live prices unavailable')
                        : '${tr('Live prices')}${at == null ? '' : ' · ${clock(at!)}'}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14)),
              ),
              busy
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: t.gold))
                  : IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: onRefresh,
                      icon: Icon(Icons.refresh_rounded, color: t.gold, size: 22),
                    ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              tile(tr('Gold 24k'), Icons.workspace_premium_rounded, gold,
                  '10 g', 10),
              const SizedBox(width: 10),
              tile(tr('Silver'), Icons.diamond_outlined, silver, '1 kg', 1000),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(
                failed
                    ? tr('Could not refresh. Showing the last price, if any.')
                    : tr('International market price. Shop prices are higher (duty, GST, making charges).'),
                style: TextStyle(color: t.muted, fontSize: 11.5, height: 1.35)),
          ),
        ],
      ),
    );
  }
}

class _Mini extends StatelessWidget {
  const _Mini(this.label, this.value, {this.light = true, this.color});
  final String label;
  final String value;
  final bool light;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  color: light ? Colors.white.withValues(alpha: 0.7) : t.muted,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.display(15.5,
                  color: color ?? (light ? Colors.white : t.text))),
        ],
      ),
    );
  }
}

class _AssetTile extends StatelessWidget {
  const _AssetTile({required this.asset, required this.hide});
  final Asset asset;
  final bool hide;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final cur = context.read<AppState>().currency;
    final up = asset.gain >= 0;
    final color = asset.colorValue;
    return AuCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      radius: 20,
      onTap: () => showAssetSheet(context, edit: asset),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(_assetIcon(asset.kind), color: color, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(asset.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontWeight: FontWeight.w600, fontSize: 15)),
                const SizedBox(height: 3),
                Text(
                    '${kAssetKinds[asset.kind] ?? 'Other'}${asset.quantity > 0 ? ' · ${asset.quantity == asset.quantity.roundToDouble() ? asset.quantity.toInt() : asset.quantity}' : ''}',
                    style: TextStyle(color: t.muted, fontSize: 12.5)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(hide ? '••••' : Fmt.money(asset.value, cur),
                  style: AppText.display(16.5)),
              const SizedBox(height: 3),
              if (asset.invested > 0 && !hide)
                Text(
                    '${up ? '+' : ''}${asset.gainPct.toStringAsFixed(1)}%',
                    style: TextStyle(
                        color: up ? Pal.income : Pal.expense,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5)),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> showAssetSheet(BuildContext context, {Asset? edit}) {
  final s = context.read<AppState>();
  final name = TextEditingController(text: edit?.name ?? '');
  String numText(double? v) => v == null || v == 0
      ? ''
      : (v == v.roundToDouble() ? v.toInt().toString() : v.toString());
  final invested = TextEditingController(text: numText(edit?.invested));
  final value = TextEditingController(text: numText(edit?.value));
  final qty = TextEditingController(text: numText(edit?.quantity));
  final symbol = TextEditingController(text: edit?.symbol ?? '');
  final note = TextEditingController(text: edit?.note ?? '');
  var kind = edit?.kind ?? 'gold';
  var color = edit?.color ?? Pal.swatches.first;
  final numFmt = [FilteringTextInputFormatter.allow(RegExp(r'^\d{0,12}(\.\d{0,4})?'))];
  const numKb = TextInputType.numberWithOptions(decimal: true);

  return showAuSheet<void>(
    context,
    title: edit == null ? 'Add asset' : 'Edit asset',
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) {
        final t = ctx.t;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  for (final e in kAssetKinds.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: AuChip(
                        label: e.value,
                        icon: _assetIcon(e.key),
                        selected: kind == e.key,
                        onTap: () => setS(() {
                          kind = e.key;
                          if (e.key == 'gold' && symbol.text.trim().isEmpty) {
                            symbol.text = 'GOLD';
                          } else if (e.key == 'silver' &&
                              symbol.text.trim().isEmpty) {
                            symbol.text = 'SILVER';
                          }
                        }),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(hintText: tr('Name (e.g. Gold coins)')),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: invested,
                    keyboardType: numKb,
                    inputFormatters: numFmt,
                    decoration: InputDecoration(
                        hintText: tr('Paid'), prefixText: '${s.currency} '),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: value,
                    keyboardType: numKb,
                    inputFormatters: numFmt,
                    decoration: InputDecoration(
                        hintText: tr('Worth now'), prefixText: '${s.currency} '),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: qty,
                    keyboardType: numKb,
                    inputFormatters: numFmt,
                    decoration: InputDecoration(
                        hintText: tr((kind == 'gold' || kind == 'silver') ? 'Grams' : 'Units (optional)')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: symbol,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                        hintText: kind == 'gold' ? 'GOLD' : (kind == 'silver' ? 'SILVER' : tr('Symbol (optional)'))),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text(
                  'Leave symbol empty to update the value yourself. With a symbol and units the value follows the live price: GOLD or SILVER per gram, or a ticker like RELIANCE.NS.',
                  style: TextStyle(color: t.muted, fontSize: 12, height: 1.4)),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: note,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(hintText: tr('Note (optional)')),
            ),
            const SizedBox(height: 14),
            SwatchRow(selected: color, onChanged: (c) => setS(() => color = c)),
            const SizedBox(height: 22),
            GoldButton(
              label: edit == null ? 'Add asset' : 'Save changes',
              icon: Icons.check_rounded,
              onTap: () async {
                final n = name.text.trim();
                final v = double.tryParse(value.text) ?? 0;
                final paid = double.tryParse(invested.text) ?? v;
                if (n.isEmpty) {
                  toast(ctx, 'Give it a name');
                  return;
                }
                if (v <= 0) {
                  toast(ctx, 'Enter what it is worth now');
                  return;
                }
                final nav = Navigator.of(ctx);
                final now = DateTime.now().millisecondsSinceEpoch;
                await s.saveAsset(Asset(
                  id: edit?.id,
                  name: n,
                  kind: kind,
                  invested: paid,
                  value: v,
                  quantity: double.tryParse(qty.text) ?? 0,
                  symbol: symbol.text.trim().toUpperCase(),
                  color: color,
                  date: edit?.date ?? now,
                  updated: now,
                  note: note.text.trim(),
                ));
                nav.pop();
              },
            ),
            if (edit != null) ...[
              const SizedBox(height: 12),
              PressScale(
                onTap: () async {
                  final nav = Navigator.of(ctx);
                  final ok = !s.confirmDelete ||
                      (await showDialog<bool>(
                            context: ctx,
                            builder: (d) => AlertDialog(
                              title: const Text('Delete this asset?'),
                              actions: [
                                TextButton(
                                    onPressed: () => Navigator.pop(d, false),
                                    child: const Text('Cancel')),
                                TextButton(
                                    onPressed: () => Navigator.pop(d, true),
                                    child: const Text('Delete')),
                              ],
                            ),
                          ) ??
                          false);
                  if (!ok) return;
                  await s.deleteAsset(edit.id!);
                  nav.pop();
                },
                child: Container(
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Pal.expense.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Text('Delete asset',
                      style: TextStyle(
                          color: Pal.expense, fontWeight: FontWeight.w700)),
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}
