import 'dart:convert';
import 'dart:io';

/// Gold and silver spot prices, in the international market.
class Spot {
  const Spot({
    required this.goldUsdOz,
    required this.silverUsdOz,
    required this.at,
  });
  final double goldUsdOz;
  final double silverUsdOz;
  final DateTime at;
}

/// Live prices and exchange rates, fetched only while the app is open and the
/// person is looking at a screen that needs them. Nothing here is sent about
/// the person: each call is a plain request for a public price.
///
/// Sources, tried in order:
///  * gold and silver: xaus.com spot (no key), then Yahoo Finance futures
///  * currency rates: open.er-api.com (daily rates, no key), then Yahoo
/// These are public pages that can change or stop working, so every call
/// returns null instead of throwing and manual values always keep working.
class PriceService {
  static const gramsPerOunce = 31.1034768;

  static Spot? _spot;
  static DateTime _spotAt = DateTime.fromMillisecondsSinceEpoch(0);
  static Map<String, double>? _usdRates; // 1 USD = x currency
  static DateTime _ratesAt = DateTime.fromMillisecondsSinceEpoch(0);

  /// The last spot price fetched, even if it is a little old.
  static Spot? get lastSpot => _spot;

  /// ISO code for the currency symbols the app offers.
  static String isoFor(String symbol) {
    switch (symbol.trim()) {
      case '₹':
        return 'INR';
      case r'$':
        return 'USD';
      case '€':
        return 'EUR';
      case '£':
        return 'GBP';
      case '¥':
        return 'JPY';
      case 'AED':
        return 'AED';
      case r'S$':
        return 'SGD';
      case '฿':
        return 'THB';
      default:
        return symbol.trim().toUpperCase();
    }
  }

  static Future<dynamic> _getJson(String url, {int maxChars = 300000}) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 8)
      ..userAgent = 'Mozilla/5.0 Arthiq';
    try {
      final req = await client.getUrl(Uri.parse(url));
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final text = await res
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 10));
      if (text.length > maxChars) return null;
      return jsonDecode(text);
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static double? _num(Object? v) =>
      v is num && v.isFinite && v > 0 ? v.toDouble() : null;

  static Future<double?> _yahoo(String symbol) async {
    final j = await _getJson(
        'https://query1.finance.yahoo.com/v8/finance/chart/${Uri.encodeComponent(symbol)}?range=1d&interval=1d');
    try {
      final result = ((j as Map)['chart'] as Map)['result'] as List;
      return _num(((result.first as Map)['meta'] as Map)['regularMarketPrice']);
    } catch (_) {
      return null;
    }
  }

  /// Gold and silver in US dollars per troy ounce. Cached for 30 seconds.
  static Future<Spot?> spot({bool force = false}) async {
    if (!force &&
        _spot != null &&
        DateTime.now().difference(_spotAt).inSeconds < 30) {
      return _spot;
    }
    double? gold, silver;
    final j = await _getJson('https://xaus.com/api/v1/spot?compact=1');
    if (j is Map) {
      final state = (j['data_state'] is Map) ? (j['data_state'] as Map)['status'] : null;
      if (state != 'unavailable') {
        gold = _num(j['spot_usd_oz']);
        silver = _num(j['silver_usd_oz']);
      }
    }
    gold ??= await _yahoo('GC=F');
    silver ??= await _yahoo('SI=F');
    if (gold == null || silver == null) return _spot; // keep the last good one
    _spot = Spot(goldUsdOz: gold, silverUsdOz: silver, at: DateTime.now());
    _spotAt = DateTime.now();
    return _spot;
  }

  /// How many units of [code] one US dollar buys. Cached for an hour.
  static Future<double?> usdTo(String code, {bool force = false}) async {
    code = code.toUpperCase();
    if (code == 'USD') return 1;
    if (!force &&
        _usdRates != null &&
        DateTime.now().difference(_ratesAt).inMinutes < 60 &&
        _usdRates!.containsKey(code)) {
      return _usdRates![code];
    }
    final j = await _getJson('https://open.er-api.com/v6/latest/USD');
    if (j is Map && j['result'] == 'success' && j['rates'] is Map) {
      final out = <String, double>{};
      (j['rates'] as Map).forEach((k, v) {
        final n = _num(v);
        if (k is String && n != null) out[k.toUpperCase()] = n;
      });
      if (out.isNotEmpty) {
        _usdRates = out;
        _ratesAt = DateTime.now();
        return out[code];
      }
    }
    if (_usdRates?.containsKey(code) ?? false) return _usdRates![code];
    return _yahoo('$code=X'); // Yahoo quotes e.g. INR=X as units per dollar
  }

  /// [amount] of currency [fromIso] expressed in [toIso], at today's rate.
  /// Null when offline and nothing is cached yet.
  static Future<double?> convert(double amount, String fromIso, String toIso,
      {bool force = false}) async {
    final from = await usdTo(fromIso, force: force);
    final to = await usdTo(toIso);
    if (from == null || to == null || from <= 0) return null;
    return amount / from * to;
  }

  /// Price of 1 gram of 24k gold or pure silver in the currency [symbol].
  /// International spot only: Indian duty, GST and jeweller margins are not
  /// included, so shop prices are higher.
  static Future<double?> metalPerGram(String metal, String currencySymbol,
      {bool force = false}) async {
    final s = await spot(force: force);
    final fx = await usdTo(isoFor(currencySymbol), force: force);
    if (s == null || fx == null) return null;
    final usdOz = metal.toUpperCase() == 'SILVER' ? s.silverUsdOz : s.goldUsdOz;
    return usdOz / gramsPerOunce * fx;
  }

  /// Latest price for an asset symbol: 'GOLD' or 'SILVER' (per gram in
  /// [currencySymbol]), or a market ticker such as RELIANCE.NS.
  static Future<double?> quote(String symbol, String currencySymbol) async {
    final u = symbol.trim().toUpperCase();
    if (u == 'GOLD' || u == 'SILVER') return metalPerGram(u, currencySymbol);
    return _yahoo(symbol.trim());
  }

  /// Value of one unit of each foreign currency in the main currency.
  /// Keys are the symbols the app uses, e.g. '$' -> 83.2 when the main
  /// currency is rupees.
  static Future<Map<String, double>> ratesFor(
      Iterable<String> foreignSymbols, String mainSymbol) async {
    final out = <String, double>{};
    final main = await usdTo(isoFor(mainSymbol), force: true);
    if (main == null) return out;
    for (final sym in foreignSymbols) {
      final other = await usdTo(isoFor(sym));
      if (other != null && other > 0) out[sym] = main / other;
    }
    return out;
  }
}
