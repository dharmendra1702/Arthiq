import 'translations.dart';

/// Arthiq speaks English, Hindi, Telugu and Kannada. Every piece of text on
/// screen goes through [tr] (the `Text` widget does it for you), so choosing a
/// language changes the whole app, not just the main screens.
///
/// How a string is translated, in order:
///  1. an exact match in the language table;
///  2. a pattern such as `Add to {}` that has a value filled in;
///  3. a line made of parts joined by " · " or " → ", each translated alone.
/// Anything with no translation (a name you typed, a number) is shown as typed.
///
/// The tables live in lib/l10n/translations.dart, generated from
/// tools/i18n/part*.py by tools/i18n/build.py.
class L10n {
  static String code = 'en';

  static const names = {
    'en': 'English',
    'hi': 'हिन्दी',
    'te': 'తెలుగు',
    'kn': 'ಕನ್ನಡ',
  };

  static const _tables = <String, Map<String, String>>{
    'hi': kHi,
    'te': kTe,
    'kn': kKn,
  };

  /// [word] in another language, for showing what a language looks like.
  static String sample(String lang, String word) =>
      lang == 'en' ? word : (_tables[lang]?[word] ?? word);

  static String? _builtFor;
  static Map<String, String> _exact = const {};
  static List<_Pattern> _patterns = const [];
  static final Map<String, String> _memo = {};

  static void _ensure() {
    if (_builtFor == code) return;
    _builtFor = code;
    _memo.clear();
    _exact = _tables[code] ?? const {};
    final list = <_Pattern>[];
    _exact.forEach((k, v) {
      if (!k.contains('{}')) return;
      final parts = k.split('{}');
      final rx = StringBuffer('^');
      for (var i = 0; i < parts.length; i++) {
        rx.write(RegExp.escape(parts[i]));
        if (i < parts.length - 1) rx.write('(.+?)');
      }
      rx.write(r'$');
      list.add(_Pattern(RegExp(rx.toString(), dotAll: true), v,
          parts.fold<int>(0, (a, p) => a + p.length)));
    });
    // The most specific pattern (most fixed text) wins.
    list.sort((a, b) => b.fixed.compareTo(a.fixed));
    _patterns = list;
  }

  static String _fill(String template, List<String> args) {
    var out = template;
    for (var i = 0; i < args.length; i++) {
      out = out.replaceAll('{$i}', args[i]);
    }
    var n = 0;
    out = out.replaceAllMapped(RegExp(r'\{\}'), (m) {
      final v = n < args.length ? args[n] : '';
      n++;
      return v;
    });
    return out;
  }

  static String _translate(String s, {bool allowSegments = true}) {
    final hit = _exact[s];
    if (hit != null) return hit;
    for (final p in _patterns) {
      final m = p.rx.firstMatch(s);
      if (m == null) continue;
      final groups = [for (var i = 1; i <= m.groupCount; i++) m.group(i)!];
      // A pattern with very little fixed text ("{} of {}") must not grab
      // ordinary sentences, so it only applies when what it captured looks
      // like a value (has a digit) or is a known word.
      if (p.fixed < 7 &&
          !groups.every((g) => RegExp(r'\d').hasMatch(g) || _exact.containsKey(g))) {
        continue;
      }
      return _fill(p.template, [for (final g in groups) _exact[g] ?? g]);
    }
    if (allowSegments) {
      for (final sep in const [' · ', ' → ']) {
        if (!s.contains(sep)) continue;
        final parts = s.split(sep);
        final out = [for (final x in parts) _translate(x, allowSegments: false)];
        var changed = false;
        for (var i = 0; i < parts.length; i++) {
          if (out[i] != parts[i]) changed = true;
        }
        if (changed) return out.join(sep);
      }
    }
    return s;
  }

  static String tr(String s) {
    if (code == 'en' || s.isEmpty) return s;
    _ensure();
    final cached = _memo[s];
    if (cached != null) return cached;
    // Keep spaces around the text as they were.
    final t = s.trim();
    String out;
    if (t.isEmpty) {
      out = s;
    } else {
      final r = _translate(t);
      out = identical(r, t) || r == t
          ? s
          : s.substring(0, s.indexOf(t)) + r + s.substring(s.indexOf(t) + t.length);
    }
    if (_memo.length > 3000) _memo.clear();
    _memo[s] = out;
    return out;
  }

  /// Translates [key] (a template with `{}`) and fills in [args].
  static String f(String key, List<Object?> args) {
    final values = [for (final a in args) '$a'];
    if (code == 'en') return _fill(key, values);
    _ensure();
    return _fill(_exact[key] ?? key, values);
  }
}

class _Pattern {
  _Pattern(this.rx, this.template, this.fixed);
  final RegExp rx;
  final String template;
  final int fixed;
}

/// Translates a UI string into the chosen language (as written if unknown).
String tr(String s) => L10n.tr(s);

/// Like [tr] for a template with `{}` holes: `trf('Left: {}', [money])`.
String trf(String key, List<Object?> args) => L10n.f(key, args);
