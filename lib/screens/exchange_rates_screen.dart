import 'dart:async';

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../l10n/strings.dart';
import '../services/prices.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/common.dart';
import '../widgets/tx.dart';

/// Currencies offered in the converter (ISO codes).
const _kCodes = [
  'INR', 'USD', 'EUR', 'GBP', 'AED', 'SAR', 'QAR', 'KWD', 'SGD', 'MYR',
  'THB', 'JPY', 'CNY', 'AUD', 'CAD', 'CHF', 'NZD', 'ZAR', 'LKR', 'NPR',
  'BDT', 'PKR',
];

/// A live currency converter you can open any time, plus the rates your own
/// accounts use when they hold a currency other than your main one.
class ExchangeRatesScreen extends StatefulWidget {
  const ExchangeRatesScreen({super.key});

  @override
  State<ExchangeRatesScreen> createState() => _ExchangeRatesScreenState();
}

class _ExchangeRatesScreenState extends State<ExchangeRatesScreen> {
  bool busy = false;
  int version = 0; // bumps to rebuild the text fields after a live update

  Future<void> _live() async {
    final s = context.read<AppState>();
    setState(() => busy = true);
    final n = await s.fetchLiveRates();
    if (!mounted) return;
    setState(() {
      busy = false;
      version++;
    });
    toast(
        context,
        n > 0
            ? tr('Rates updated')
            : tr('Could not fetch rates. Check your internet.'));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final cur = s.foreignCurrencies;
    final main = s.currency.trim();
    final at = s.ratesUpdatedAt;
    return Scaffold(
      backgroundColor: t.bg,
      appBar: AppBar(
        backgroundColor: t.bg,
        surfaceTintColor: Colors.transparent,
        title: Text(tr('Exchange rates'), style: AppText.display(24)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
        children: [
          _Converter(mainSymbol: main),
          const SizedBox(height: 22),
          Text(tr('Rates used for your accounts'),
              style: AppText.display(20)),
          const SizedBox(height: 6),
          Text(
              '${tr('Main currency')}: $main. ${tr('Give each other currency its value in your main currency, and totals add up correctly.')}',
              style: TextStyle(color: t.muted, height: 1.4, fontSize: 13.5)),
          const SizedBox(height: 14),
          if (cur.isEmpty)
            AuCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                  tr('Set a different currency on an account and it will appear here.'),
                  style: TextStyle(color: t.muted, height: 1.4)),
            )
          else ...[
            GoldButton(
              label: busy ? tr('Fetching…') : tr('Get today\'s rates'),
              icon: Icons.cloud_download_rounded,
              onTap: busy ? () {} : _live,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 8, 4, 12),
              child: Text(
                  at == null
                      ? tr('Needs internet. Rates update once a day.')
                      : '${tr('Last updated')}: ${Fmt.day(at)} ${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')}',
                  style: TextStyle(color: t.muted, fontSize: 12.5)),
            ),
            for (final c in cur)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _RateRow(key: ValueKey('${c}_$version'), currency: c),
              ),
          ],
          Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text('Rates by Exchange Rate API (exchangerate-api.com)',
                textAlign: TextAlign.center,
                style: TextStyle(color: t.muted, fontSize: 11.5)),
          ),
        ],
      ),
    );
  }
}

/// Type an amount, pick two currencies, see today's value. Needs internet.
class _Converter extends StatefulWidget {
  const _Converter({required this.mainSymbol});
  final String mainSymbol;

  @override
  State<_Converter> createState() => _ConverterState();
}

class _ConverterState extends State<_Converter> {
  final _amount = TextEditingController(text: '1');
  late String from = PriceService.isoFor(widget.mainSymbol);
  String to = 'USD';
  double? result;
  double? unit; // value of 1 [from] in [to]
  bool loading = false, failed = false;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    if (!_kCodes.contains(from)) from = 'INR';
    if (from == to) to = 'EUR';
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _amount.dispose();
    super.dispose();
  }

  void _later() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 450), _run);
  }

  Future<void> _run({bool force = false}) async {
    final a = double.tryParse(_amount.text.trim());
    if (a == null) {
      if (mounted) setState(() => result = null);
      return;
    }
    setState(() {
      loading = true;
      failed = false;
    });
    final one = await PriceService.convert(1, from, to, force: force);
    if (!mounted) return;
    setState(() {
      loading = false;
      failed = one == null;
      unit = one;
      result = one == null ? null : one * a;
    });
  }

  void _swap() {
    HapticFeedback.selectionClick();
    setState(() {
      final x = from;
      from = to;
      to = x;
    });
    _run();
  }

  Widget _picker(String value, ValueChanged<String> onPick) {
    final t = context.t;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: t.surface2,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: t.line),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value,
            isExpanded: true,
            dropdownColor: t.surface,
            iconEnabledColor: t.gold,
            items: [
              for (final c in _kCodes)
                DropdownMenuItem(
                  value: c,
                  child: Text(c,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ),
            ],
            onChanged: (v) {
              if (v == null) return;
              onPick(v);
              _run();
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return AuCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.currency_exchange_rounded, color: t.gold),
            const SizedBox(width: 10),
            Expanded(
                child: Text(tr('Currency converter'),
                    style: AppText.display(20))),
            IconButton(
              tooltip: tr('Refresh'),
              onPressed: loading ? null : () => _run(force: true),
              icon: Icon(Icons.refresh_rounded, color: t.gold),
            ),
          ]),
          const SizedBox(height: 10),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d{0,12}(\.\d{0,4})?')),
            ],
            style: AppText.display(28),
            onChanged: (_) => _later(),
            decoration: InputDecoration(labelText: tr('Amount')),
          ),
          const SizedBox(height: 12),
          Row(children: [
            _picker(from, (v) => setState(() => from = v)),
            IconButton(
              tooltip: tr('Swap'),
              onPressed: _swap,
              icon: Icon(Icons.swap_horiz_rounded, color: t.gold),
            ),
            _picker(to, (v) => setState(() => to = v)),
          ]),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: loading
                ? SizedBox(
                    key: const ValueKey('l'),
                    height: 44,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                              strokeWidth: 2.4, color: t.gold)),
                    ),
                  )
                : failed
                    ? Text(tr('Could not fetch rates. Check your internet.'),
                        key: const ValueKey('f'),
                        style: TextStyle(color: Pal.expense))
                    : result == null
                        ? const SizedBox(key: ValueKey('n'), height: 44)
                        : Column(
                            key: ValueKey('r$result$to'),
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${_fmt(result!)} $to',
                                  style: AppText.display(32, color: t.gold)),
                              if (unit != null)
                                Padding(
                                  padding: const EdgeInsets.only(top: 4),
                                  child: Text('1 $from = ${_fmt(unit!)} $to',
                                      style: TextStyle(
                                          color: t.muted, fontSize: 13.5)),
                                ),
                            ],
                          ),
          ),
        ],
      ),
    );
  }

  String _fmt(double v) {
    final d = v >= 100 ? 2 : (v >= 1 ? 3 : 5);
    final s = v.toStringAsFixed(d);
    return s.contains('.') ? s.replaceFirst(RegExp(r'0+$'), '').replaceFirst(RegExp(r'\.$'), '') : s;
  }
}

class _RateRow extends StatefulWidget {
  const _RateRow({super.key, required this.currency});
  final String currency;

  @override
  State<_RateRow> createState() => _RateRowState();
}

class _RateRowState extends State<_RateRow> {
  late final TextEditingController _c;

  @override
  void initState() {
    super.initState();
    final r = context.read<AppState>().rates[widget.currency];
    _c = TextEditingController(text: r == null ? '' : r.toString());
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final t = context.t;
    final cur = widget.currency.trim();
    return AuCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: t.gold.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(cur,
                    style: TextStyle(
                        color: t.gold,
                        fontWeight: FontWeight.w800,
                        fontSize: 17)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('1 $cur  =  ? ${s.currency.trim()}',
                    style: TextStyle(color: t.muted, fontSize: 14)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'^\d{0,9}(\.\d{0,6})?')),
            ],
            style: AppText.display(24),
            onChanged: (v) {
              final d = double.tryParse(v.trim());
              if (d != null && d > 0) s.setRate(widget.currency, d);
            },
            decoration: InputDecoration(
              labelText: '${tr('Value of 1')} $cur',
              suffixText: s.currency.trim(),
            ),
          ),
        ],
      ),
    );
  }
}
