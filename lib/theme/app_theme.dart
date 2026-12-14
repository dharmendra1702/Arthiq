import 'package:flutter/material.dart';

/// Brand palette: deep ink, warm ivory, champagne gold.
class Pal {
  static const gold = Color(0xFFD4AF37);
  static const goldDeep = Color(0xFFB8922B);
  static const champagne = Color(0xFFF3E2A9);
  static const income = Color(0xFF1E9E6A);
  static const expense = Color(0xFFD64550);
  static const warn = Color(0xFFE9A23B);

  static const goldGrad = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [champagne, gold, goldDeep],
  );
  static const goldGradDeep = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFC9A227), Color(0xFF8F6B10)],
  );

  /// Curated, cohesive swatches for accounts, categories and goals.
  static const swatches = <int>[
    0xFF0A6B52,
    0xFFD4AF37,
    0xFF5BC0BE,
    0xFFE07A5F,
    0xFF81B29A,
    0xFF9B8AE0,
    0xFFF2CC8F,
    0xFF6C9BD2,
    0xFFD98BB0,
    0xFFB5C99A,
    0xFFE9A23B,
    0xFF7FB7BE,
    0xFFC08497,
  ];
}

/// The colour themes Arthiq ships. Each has a light and a dark variant.
enum AppPalette { emerald, sapphire, rosewood, graphite, saffron }

extension AppPaletteX on AppPalette {
  String get label => switch (this) {
        AppPalette.emerald => 'Emerald',
        AppPalette.sapphire => 'Sapphire',
        AppPalette.rosewood => 'Rosewood',
        AppPalette.graphite => 'Graphite',
        AppPalette.saffron => 'Saffron',
      };

  Tokens tokens(bool dark) => switch (this) {
        AppPalette.emerald => dark ? Tokens.emeraldDark : Tokens.emeraldLight,
        AppPalette.sapphire =>
          dark ? Tokens.sapphireDark : Tokens.sapphireLight,
        AppPalette.rosewood =>
          dark ? Tokens.rosewoodDark : Tokens.rosewoodLight,
        AppPalette.graphite =>
          dark ? Tokens.graphiteDark : Tokens.graphiteLight,
        AppPalette.saffron => dark ? Tokens.saffronDark : Tokens.saffronLight,
      };
}

@immutable
class Tokens extends ThemeExtension<Tokens> {
  const Tokens({
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.line,
    required this.text,
    required this.muted,
    required this.gold,
    required this.gold2,
    required this.gold3,
    required this.onGold,
    required this.heroA,
    required this.heroB,
    required this.heroC,
    required this.hi,
  });

  final Color bg;
  final Color surface;
  final Color surface2;
  final Color line;
  final Color text;
  final Color muted;

  /// Main accent. Named "gold" for history: it is the theme's primary colour.
  final Color gold;

  /// Light and deep shades of the primary colour.
  final Color gold2;
  final Color gold3;
  final Color onGold;

  /// Three stops of the balance-card gradient (always a dark card).
  final Color heroA;
  final Color heroB;
  final Color heroC;

  /// Warm highlight used for small accents (readable on this theme's surface).
  final Color hi;

  LinearGradient get grad => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [gold2, gold, gold3],
      );

  LinearGradient get gradDeep => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [gold, gold3],
      );

  LinearGradient get heroGrad => LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [heroA, heroB, heroC],
      );

  @override
  Tokens copyWith({Color? bg, Color? surface, Color? surface2, Color? line}) =>
      Tokens(
        bg: bg ?? this.bg,
        surface: surface ?? this.surface,
        surface2: surface2 ?? this.surface2,
        line: line ?? this.line,
        text: text,
        muted: muted,
        gold: gold,
        gold2: gold2,
        gold3: gold3,
        onGold: onGold,
        heroA: heroA,
        heroB: heroB,
        heroC: heroC,
        hi: hi,
      );

  @override
  Tokens lerp(ThemeExtension<Tokens>? other, double t) {
    if (other is! Tokens) return this;
    Color l(Color a, Color b) => Color.lerp(a, b, t)!;
    return Tokens(
      bg: l(bg, other.bg),
      surface: l(surface, other.surface),
      surface2: l(surface2, other.surface2),
      line: l(line, other.line),
      text: l(text, other.text),
      muted: l(muted, other.muted),
      gold: l(gold, other.gold),
      gold2: l(gold2, other.gold2),
      gold3: l(gold3, other.gold3),
      onGold: l(onGold, other.onGold),
      heroA: l(heroA, other.heroA),
      heroB: l(heroB, other.heroB),
      heroC: l(heroC, other.heroC),
      hi: l(hi, other.hi),
    );
  }

  // Emerald: the Arthiq brand. Ivory paper with deep green, or a green night.
  static const emeraldLight = Tokens(
    bg: Color(0xFFF7F2E7),
    surface: Color(0xFFFFFDF8),
    surface2: Color(0xFFEFE8D6),
    line: Color(0xFFE5DCC8),
    text: Color(0xFF10261F),
    muted: Color(0xFF5B6B63),
    gold: Color(0xFF0A6B52),
    gold2: Color(0xFF2FA37F),
    gold3: Color(0xFF064A39),
    onGold: Color(0xFFFFFFFF),
    heroA: Color(0xFF0E7A5E),
    heroB: Color(0xFF0A5A45),
    heroC: Color(0xFF06382C),
    hi: Color(0xFF7E5806),
  );
  static const emeraldDark = Tokens(
    bg: Color(0xFF06201B),
    surface: Color(0xFF0C2B25),
    surface2: Color(0xFF133830),
    line: Color(0xFF1D4A3E),
    text: Color(0xFFF2ECDD),
    muted: Color(0xFF9FB5AB),
    gold: Color(0xFF2FBE93),
    gold2: Color(0xFF7FE0BF),
    gold3: Color(0xFF1B8B6A),
    onGold: Color(0xFF04201A),
    heroA: Color(0xFF0F5C47),
    heroB: Color(0xFF0A3F33),
    heroC: Color(0xFF06241E),
    hi: Color(0xFFE5B247),
  );

  // Sapphire: navy and blue.
  static const sapphireLight = Tokens(
    bg: Color(0xFFF2F5FA),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFE6ECF6),
    line: Color(0xFFD3DCEC),
    text: Color(0xFF0F1B30),
    muted: Color(0xFF5A6A85),
    gold: Color(0xFF1F4E8C),
    gold2: Color(0xFF4D7FC4),
    gold3: Color(0xFF143762),
    onGold: Color(0xFFFFFFFF),
    heroA: Color(0xFF285CA3),
    heroB: Color(0xFF1B427A),
    heroC: Color(0xFF0F2750),
    hi: Color(0xFF8A5E0F),
  );
  static const sapphireDark = Tokens(
    bg: Color(0xFF07142B),
    surface: Color(0xFF0D1F3E),
    surface2: Color(0xFF152A4F),
    line: Color(0xFF22406E),
    text: Color(0xFFE8F0FF),
    muted: Color(0xFF93A8C9),
    gold: Color(0xFF6EA8F0),
    gold2: Color(0xFFB4D2FA),
    gold3: Color(0xFF3F78C8),
    onGold: Color(0xFF06142B),
    heroA: Color(0xFF1C4A8A),
    heroB: Color(0xFF12305C),
    heroC: Color(0xFF0A1C3A),
    hi: Color(0xFFE3B866),
  );

  // Rosewood: burgundy and rose-gold.
  static const rosewoodLight = Tokens(
    bg: Color(0xFFFAF2EF),
    surface: Color(0xFFFFFBF9),
    surface2: Color(0xFFF3E4DF),
    line: Color(0xFFE6D2CB),
    text: Color(0xFF2E1419),
    muted: Color(0xFF7A5A5F),
    gold: Color(0xFF7A2E3A),
    gold2: Color(0xFFB0596A),
    gold3: Color(0xFF55202A),
    onGold: Color(0xFFFFFFFF),
    heroA: Color(0xFF8E3846),
    heroB: Color(0xFF6A2632),
    heroC: Color(0xFF431820),
    hi: Color(0xFF8A5A2B),
  );
  static const rosewoodDark = Tokens(
    bg: Color(0xFF1A0C10),
    surface: Color(0xFF27141A),
    surface2: Color(0xFF351C24),
    line: Color(0xFF4B2933),
    text: Color(0xFFF7E9EA),
    muted: Color(0xFFB79AA0),
    gold: Color(0xFFF09AA8),
    gold2: Color(0xFFF8C6CE),
    gold3: Color(0xFFC96478),
    onGold: Color(0xFF2A0C14),
    heroA: Color(0xFF7A2E3E),
    heroB: Color(0xFF55202C),
    heroC: Color(0xFF330F18),
    hi: Color(0xFFE8B27A),
  );

  // Graphite: calm charcoal, nearly monochrome.
  static const graphiteLight = Tokens(
    bg: Color(0xFFF3F3F1),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFE8E9E6),
    line: Color(0xFFD6D8D4),
    text: Color(0xFF16181B),
    muted: Color(0xFF62666D),
    gold: Color(0xFF2B2F36),
    gold2: Color(0xFF5A606B),
    gold3: Color(0xFF16181B),
    onGold: Color(0xFFFFFFFF),
    heroA: Color(0xFF3A4048),
    heroB: Color(0xFF282C32),
    heroC: Color(0xFF16181B),
    hi: Color(0xFF8A6D2B),
  );
  static const graphiteDark = Tokens(
    bg: Color(0xFF0E1012),
    surface: Color(0xFF16191C),
    surface2: Color(0xFF202428),
    line: Color(0xFF2F353B),
    text: Color(0xFFECEEF0),
    muted: Color(0xFF9AA0A8),
    gold: Color(0xFFD6D9DE),
    gold2: Color(0xFFF0F2F4),
    gold3: Color(0xFF9AA0A8),
    onGold: Color(0xFF111316),
    heroA: Color(0xFF353B43),
    heroB: Color(0xFF23272D),
    heroC: Color(0xFF14171A),
    hi: Color(0xFFC9A55B),
  );

  // Saffron: warm amber on cream, or a deep brown night.
  static const saffronLight = Tokens(
    bg: Color(0xFFFBF4E8),
    surface: Color(0xFFFFFCF6),
    surface2: Color(0xFFF5EAD6),
    line: Color(0xFFE8D9BC),
    text: Color(0xFF2A1A0A),
    muted: Color(0xFF7A6650),
    gold: Color(0xFFB4540A),
    gold2: Color(0xFFDB8338),
    gold3: Color(0xFF7E3A06),
    onGold: Color(0xFFFFFFFF),
    heroA: Color(0xFFC05E12),
    heroB: Color(0xFF9A4707),
    heroC: Color(0xFF6A2E04),
    hi: Color(0xFF8A6A10),
  );
  static const saffronDark = Tokens(
    bg: Color(0xFF1B1007),
    surface: Color(0xFF281910),
    surface2: Color(0xFF36231A),
    line: Color(0xFF4D3524),
    text: Color(0xFFF8ECDC),
    muted: Color(0xFFBCA58C),
    gold: Color(0xFFF0A15A),
    gold2: Color(0xFFF8CE9F),
    gold3: Color(0xFFC77A2E),
    onGold: Color(0xFF2A1403),
    heroA: Color(0xFF8A4A10),
    heroB: Color(0xFF5E320A),
    heroC: Color(0xFF3A1E06),
    hi: Color(0xFFF2CD7A),
  );
}

extension TokensX on BuildContext {
  Tokens get t => Theme.of(this).extension<Tokens>()!;
}

class AppText {
  /// Classic serif used for headings and every big number.
  static TextStyle display(double size,
          {Color? color, FontWeight w = FontWeight.w600}) =>
      TextStyle(
        fontFamily: 'Lora',
        fontSize: size,
        fontWeight: w,
        color: color,
        height: 1.1,
        letterSpacing: -0.4,
      );

  /// Handwriting accent (greetings, notes, taglines). Never for amounts.
  static TextStyle hand(double size, {Color? color, FontWeight w = FontWeight.w600}) =>
      TextStyle(fontFamily: 'Caveat', fontSize: size, fontWeight: w, color: color, height: 1.05);
}

class AppTheme {
  static ThemeData dark(AppPalette p) =>
      _build(Brightness.dark, p.tokens(true));
  static ThemeData light(AppPalette p) =>
      _build(Brightness.light, p.tokens(false));

  static ThemeData _build(Brightness b, Tokens t) {
    final scheme = ColorScheme(
      brightness: b,
      primary: t.gold,
      onPrimary: t.onGold,
      secondary: t.gold,
      onSecondary: t.onGold,
      error: Pal.expense,
      onError: Colors.white,
      surface: t.surface,
      onSurface: t.text,
      surfaceContainerLow: t.surface,
      surfaceContainer: t.surface,
      surfaceContainerHigh: t.surface2,
      surfaceContainerHighest: t.surface2,
      outline: t.line,
    );
    final base = ThemeData(brightness: b, useMaterial3: true);
    final text = base.textTheme
        .apply(fontFamily: 'Lora', bodyColor: t.text, displayColor: t.text);

    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: c, width: w),
        );

    return base.copyWith(
      colorScheme: scheme,
      scaffoldBackgroundColor: t.bg,
      textTheme: text,
      extensions: [t],
      splashFactory: InkSparkle.splashFactory,
      dividerColor: t.line,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        TargetPlatform.android: ZoomPageTransitionsBuilder(),
      }),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: t.surface2,
        hintStyle: TextStyle(color: t.muted),
        labelStyle: TextStyle(color: t.muted),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        border: border(Colors.transparent),
        enabledBorder: border(Colors.transparent),
        focusedBorder: border(t.gold, 1.4),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: t.surface,
        surfaceTintColor: Colors.transparent,
        modalBackgroundColor: t.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: t.surface2,
        contentTextStyle: TextStyle(color: t.text),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? t.onGold : t.muted),
        trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? t.gold : t.surface2),
        trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
      ),
    );
  }
}
