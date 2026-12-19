import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Text;
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/common.dart';
import '../widgets/segmented.dart';
import '../widgets/tx.dart';
import 'tracking_screen.dart';

/// First launch: a welcome, a two-tap demo, name, look, the private vault,
/// tracking, then a short "all set" screen. Every page can be swiped, and Skip jumps to the end
/// with the defaults.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  // Welcome, try it, name, look, private vault, [tracking only when SMS
  // reading is built in], then "all set".
  static const _last = kSmsEnabled ? 6 : 5; // the "all set" page
  static const _steps = _last; // pages shown in the progress dots

  final _page = PageController();
  final _name = TextEditingController();
  final _age = TextEditingController();
  int _i = 0;
  late String _pick = kSmsEnabled ? 'sms' : 'manual';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _name.addListener(_onName);
  }

  void _onName() => setState(() {});

  @override
  void dispose() {
    _name.removeListener(_onName);
    _page.dispose();
    _name.dispose();
    _age.dispose();
    super.dispose();
  }

  void _go(int to) {
    FocusScope.of(context).unfocus();
    _page.animateToPage(to,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic);
  }

  void _next() {
    if (_i < _last) _go(_i + 1);
  }

  void _back() {
    if (_i > 0) _go(_i - 1);
  }

  void _skip() {
    setState(() => _pick = 'manual');
    _go(_last);
  }

  Future<void> _complete() async {
    if (_busy) return;
    _busy = true;
    final s = context.read<AppState>();
    // Opening Home replaces this screen, so keep the navigator for the
    // SMS setup page that may follow.
    final nav = Navigator.of(context, rootNavigator: true);
    final wantsSms = _pick == 'sms' && kSmsEnabled;
    if (_name.text.trim().isNotEmpty) await s.setName(_name.text);
    final a = int.tryParse(_age.text.trim());
    if (a != null) await s.setAge(a);
    if (!wantsSms) await s.setTrackMode('manual');
    await s.setOnboarded();
    if (wantsSms) {
      nav.push(MaterialPageRoute(builder: (_) => const TrackingScreen()));
    }
  }

  String get _cta {
    if (_i == 0) return 'Get started';
    if (_i == _last - 1) return 'Start using Arthiq';
    if (_i == _last) return 'Open Arthiq';
    return 'Next';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    context.select<AppState, String>((s) => s.language);
    return PopScope(
      canPop: _i == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              _topBar(t),
              Expanded(
                child: PageView(
                  controller: _page,
                  onPageChanged: (v) {
                    FocusScope.of(context).unfocus();
                    setState(() => _i = v);
                  },
                  children: [
                    const _WelcomePage(),
                    const _TryPage(),
                    _NamePage(name: _name, age: _age),
                    const _LookPage(),
                    const _VaultPage(),
                    if (kSmsEnabled)
                      _TrackPage(
                          pick: _pick,
                          onPick: (v) => setState(() => _pick = v)),
                    _DonePage(active: _i == _last, name: _name.text.trim()),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 8, 28, 22),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GoldButton(
                        label: _cta, onTap: _i == _last ? _complete : _next),
                    if (_i == 0)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text('or just swipe',
                            style: AppText.hand(22, color: t.muted)),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _topBar(Tokens t) {
    if (_i == _last) return const SizedBox(height: 56);
    return SizedBox(
      height: 56,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
        child: Row(
          children: [
            SizedBox(
              width: 44,
              child: _i > 0
                  ? IconButton(
                      onPressed: _back,
                      tooltip: tr('Back'),
                      icon: Icon(Icons.arrow_back_rounded, color: t.muted),
                    )
                  : null,
            ),
            const SizedBox(width: 4),
            for (var k = 0; k < _steps; k++)
              AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                margin: const EdgeInsets.only(right: 6),
                width: _i == k ? 26 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: _i == k ? t.gold : t.line,
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            const Spacer(),
            if (_i < _last - 1)
              TextButton(
                onPressed: _skip,
                child: Text('Skip', style: TextStyle(color: t.muted)),
              ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- shared bits

class _PageShell extends StatelessWidget {
  const _PageShell({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.fromLTRB(28, 10, 28, 24),
        child: child,
      );
}

class _Head extends StatelessWidget {
  const _Head(this.title, this.sub);
  final String title;
  final String sub;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title,
            style: AppText.display(32, w: FontWeight.w700)
                .copyWith(letterSpacing: -0.7, height: 1.15)),
        const SizedBox(height: 10),
        Text(sub, style: TextStyle(fontSize: 15, color: t.muted, height: 1.4)),
      ],
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(22, 20, 22, 16),
    this.radius = 28,
  });
  final Widget child;
  final EdgeInsets padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [t.heroA, t.heroB, t.heroC],
          stops: const [0, 0.55, 1],
        ),
        boxShadow: [
          BoxShadow(
              color: t.heroC.withValues(alpha: 0.35),
              blurRadius: 28,
              offset: const Offset(0, 14)),
        ],
      ),
      child: child,
    );
  }
}

String _money(String cur, int n) {
  final c = cur.trim();
  final f = NumberFormat.decimalPattern(c == '₹' ? 'en_IN' : 'en_US');
  return '$c ${f.format(n.abs())}';
}

// -------------------------------------------------------------------- welcome

class _WelcomePage extends StatelessWidget {
  const _WelcomePage();

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final cur = context.select<AppState, String>((s) => s.currency);
    return _PageShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: Image.asset('assets/icon/arthiq_icon.png',
                    width: 68,
                    height: 68,
                    cacheWidth: 204,
                    semanticLabel: 'Arthiq'),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Arthiq',
                        style: AppText.display(44, color: t.gold, w: FontWeight.w700)
                            .copyWith(letterSpacing: -1, height: 1)),
                    const SizedBox(height: 6),
                    Text(kTagline, style: AppText.hand(28, color: t.muted)),
                  ],
                ),
              ),
            ],
          ).animate().fadeIn(duration: 600.ms).slideY(begin: 0.08, end: 0),
          const SizedBox(height: 32),
          _HeroCard(
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 14),
            radius: 30,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Net worth',
                    style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.72))),
                const SizedBox(height: 4),
                Text(_money(cur, 486200),
                    style: AppText.display(36, color: Colors.white)),
                const SizedBox(height: 6),
                const SizedBox(height: 140, width: double.infinity, child: _RiseChart()),
              ],
            ),
          )
              .animate(delay: 250.ms)
              .fadeIn(duration: 700.ms)
              .slideY(begin: 0.06, end: 0),
          const SizedBox(height: 28),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: Text(
              'Your entries stay on this phone. Nothing leaves it unless you switch on Drive backup.',
              style: TextStyle(fontSize: 16, height: 1.55, color: t.muted),
            ),
          ).animate(delay: 500.ms).fadeIn(duration: 700.ms),
        ],
      ),
    );
  }
}

class _RiseChart extends StatefulWidget {
  const _RiseChart();

  @override
  State<_RiseChart> createState() => _RiseChartState();
}

class _RiseChartState extends State<_RiseChart> with TickerProviderStateMixin {
  late final AnimationController _draw = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 3400))
    ..forward();
  late final AnimationController _pulse = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2200))
    ..repeat();

  @override
  void dispose() {
    _draw.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: Listenable.merge([_draw, _pulse]),
        builder: (_, __) => CustomPaint(
          size: Size.infinite,
          painter: _RisePainter(_draw.value, _pulse.value),
        ),
      ),
    );
  }
}

class _RisePainter extends CustomPainter {
  _RisePainter(this.t, this.pulse);
  final double t;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 310;
    final sy = size.height / 140;
    final path = Path()..moveTo(4 * sx, 112 * sy);
    void cub(double a, double b, double c, double d, double e, double f) =>
        path.cubicTo(a * sx, b * sy, c * sx, d * sy, e * sx, f * sy);
    cub(28, 108, 40, 96, 62, 98);
    cub(84, 100, 96, 86, 118, 72);
    cub(140, 58, 150, 74, 172, 52);
    cub(194, 30, 214, 40, 238, 26);
    cub(262, 12, 278, 18, 306, 8);

    final draw = Curves.easeInOutCubic.transform(((t - 0.12) / 0.78).clamp(0.0, 1.0));
    final metric = path.computeMetrics().first;
    final shown = metric.extractPath(0, metric.length * draw);

    final fillA = ((t - 0.55) / 0.35).clamp(0.0, 1.0);
    if (fillA > 0) {
      final area = Path.from(path)
        ..lineTo(306 * sx, size.height)
        ..lineTo(4 * sx, size.height)
        ..close();
      canvas.drawPath(
        area,
        Paint()
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(0, size.height),
            [
              Colors.white.withValues(alpha: 0.22 * fillA),
              Colors.white.withValues(alpha: 0),
            ],
          ),
      );
    }

    const line = Color(0xFFF3E6BF);
    canvas.drawPath(
      shown,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..color = line,
    );

    if (draw >= 1) {
      final tip = Offset(306 * sx, 8 * sy);
      canvas.drawCircle(
        tip,
        5 + 11 * pulse,
        Paint()..color = line.withValues(alpha: 0.55 * (1 - pulse)),
      );
      canvas.drawCircle(tip, 5, Paint()..color = line);
    }
  }

  @override
  bool shouldRepaint(_RisePainter old) => old.t != t || old.pulse != pulse;
}

// ------------------------------------------------------------------- try it

class _Def {
  const _Def(this.name, this.amt, this.icon);
  final String name;
  final int amt;
  final IconData icon;
}

class _Entry {
  const _Entry(this.id, this.def);
  final int id;
  final _Def def;
}

class _TryPage extends StatefulWidget {
  const _TryPage();

  @override
  State<_TryPage> createState() => _TryPageState();
}

class _TryPageState extends State<_TryPage> {
  static const _defs = [
    _Def('Chai', -20, Icons.coffee_rounded),
    _Def('Groceries', -850, Icons.shopping_basket_rounded),
    _Def('Auto', -120, Icons.electric_rickshaw_rounded),
    _Def('Salary', 50000, Icons.account_balance_wallet_rounded),
  ];

  int _bal = 24500;
  int _n = 0;
  final _entries = <_Entry>[];

  void _add(_Def d) {
    HapticFeedback.selectionClick();
    setState(() {
      _bal += d.amt;
      _entries.insert(0, _Entry(_n++, d));
      if (_entries.length > 3) _entries.removeLast();
    });
  }

  void _reset() => setState(() {
        _bal = 24500;
        _entries.clear();
      });

  String _label(String cur, int amt) =>
      '${amt < 0 ? '−' : '+'} ${_money(cur, amt)}';

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final cur = context.select<AppState, String>((s) => s.currency);

    Widget chip(_Def d) => PressScale(
          onTap: () => _add(d),
          child: Container(
            height: 62,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: t.line),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                      color: t.surface2,
                      borderRadius: BorderRadius.circular(12)),
                  child: Icon(d.icon, size: 20, color: t.gold),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w600)),
                      Text(_label(cur, d.amt),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12.5, color: t.muted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );

    return _PageShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Head('Two taps.', 'That is all it takes to log a spend.'),
          const SizedBox(height: 4),
          Text('Just a demo. Nothing here is saved.',
              style: TextStyle(fontSize: 13, color: t.muted)),
          const SizedBox(height: 18),
          _HeroCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Wallet',
                    style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.72))),
                TweenAnimationBuilder<double>(
                  tween: Tween(end: _bal.toDouble()),
                  duration: const Duration(milliseconds: 500),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, __) => Text(_money(cur, v.round()),
                      style: AppText.display(38, color: Colors.white)),
                ),
                Text('Tap a chip to log it',
                    style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white.withValues(alpha: 0.66))),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              const Text('Recent',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              const Spacer(),
              TextButton(
                onPressed: _reset,
                style: TextButton.styleFrom(
                    minimumSize: const Size(48, 32),
                    padding: const EdgeInsets.symmetric(horizontal: 8)),
                child: Text('Reset', style: TextStyle(color: t.muted)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 160,
            child: _entries.isEmpty
                ? Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: t.line, width: 1.5),
                    ),
                    child: Text('Entries you tap will show up here',
                        style: TextStyle(fontSize: 14, color: t.muted)),
                  )
                : Column(
                    children: [
                      for (final e in _entries)
                        Container(
                          key: ValueKey(e.id),
                          height: 46,
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            color: t.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: t.line),
                          ),
                          child: Row(
                            children: [
                              Icon(e.def.icon, size: 22, color: t.gold),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(e.def.name,
                                    style: const TextStyle(
                                        fontSize: 15,
                                        fontWeight: FontWeight.w600)),
                              ),
                              Text(_label(cur, e.def.amt),
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color:
                                          e.def.amt > 0 ? t.gold : t.text)),
                            ],
                          ),
                        )
                            .animate(key: ValueKey(e.id))
                            .fadeIn(duration: 300.ms)
                            .slideY(begin: -0.25, end: 0, curve: Curves.easeOutCubic),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: chip(_defs[0])),
            const SizedBox(width: 10),
            Expanded(child: chip(_defs[1])),
          ]),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: chip(_defs[2])),
            const SizedBox(width: 10),
            Expanded(child: chip(_defs[3])),
          ]),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ make it yours

class _NamePage extends StatelessWidget {
  const _NamePage({required this.name, required this.age});
  final TextEditingController name;
  final TextEditingController age;

  String _greeting() {
    final h = DateTime.now().hour;
    final g = h < 12
        ? tr('Good morning')
        : h < 17
            ? tr('Good afternoon')
            : tr('Good evening');
    return '$g,';
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final typed = name.text.trim();
    return _PageShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Head('Make it yours',
              'Both are optional. This is how Home will greet you.'),
          const SizedBox(height: 20),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(22, 18, 22, 12),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(26),
              border: Border.all(color: t.line),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_greeting(),
                    style: TextStyle(fontSize: 17, color: t.muted)),
                SizedBox(
                  height: 72,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.bottomLeft,
                          child: Text(
                            typed.isEmpty ? tr('Your name') : typed,
                            maxLines: 1,
                            style: AppText.hand(64,
                                color: typed.isEmpty
                                    ? t.muted.withValues(alpha: 0.5)
                                    : t.gold),
                          ),
                        ),
                      ),
                      Container(
                        width: 3,
                        height: 48,
                        margin: const EdgeInsets.only(left: 4, bottom: 6),
                        decoration: BoxDecoration(
                            color: t.gold2,
                            borderRadius: BorderRadius.circular(2)),
                      )
                          .animate(onPlay: (c) => c.repeat(reverse: true))
                          .fade(begin: 1, end: 0.1, duration: 550.ms),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          TextField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.next,
            decoration: InputDecoration(hintText: tr('Your name (optional)')),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: age,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            decoration: InputDecoration(hintText: tr('Your age (optional)')),
          ),
          const SizedBox(height: 14),
          Text(
            'When you install and when you update, Arthiq tells its developer your name, age, app version and your city (worked out from your internet connection). Never your money, notes or messages.',
            style: TextStyle(color: t.muted, fontSize: 12, height: 1.5),
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ pick your look

class _LookPage extends StatelessWidget {
  const _LookPage();

  static const _currencies = ['₹', '\$', '€', '£', '¥', 'AED ', 'S\$', '฿'];
  static const _bars = [30.0, 46.0, 38.0, 62.0, 50.0, 74.0, 58.0];

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final t = context.t;
    final dark = Theme.of(context).brightness == Brightness.dark;

    Widget label(String text) => Padding(
          padding: const EdgeInsets.only(top: 20, bottom: 10),
          child: Text(text, style: TextStyle(fontSize: 14, color: t.muted)),
        );

    return _PageShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Head('Pick your look',
              'Every theme has a light and a dark version.'),
          const SizedBox(height: 18),
          _HeroCard(
            radius: 26,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: SizedBox(
              height: 100,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Preview',
                          style: TextStyle(
                              fontSize: 13,
                              color: Colors.white.withValues(alpha: 0.72))),
                      const SizedBox(height: 2),
                      Text('${s.currency.trim()} 12,480',
                          style: AppText.display(30, color: Colors.white)),
                    ],
                  ),
                  const Spacer(),
                  Align(
                    alignment: Alignment.bottomRight,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (var i = 0; i < _bars.length; i++)
                          Container(
                            width: 9,
                            height: _bars[i],
                            margin: EdgeInsets.only(left: i == 0 ? 0 : 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(
                                  alpha: i == _bars.length - 1 ? 1 : 0.5),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          )
                              .animate(delay: (i * 60).ms)
                              .scaleY(
                                  begin: 0.2,
                                  end: 1,
                                  alignment: Alignment.bottomCenter,
                                  duration: 700.ms,
                                  curve: Curves.easeOutCubic)
                              .fadeIn(duration: 300.ms),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          label('Mode'),
          AuSegmented<ThemeMode>(
            options: const [
              (ThemeMode.system, 'System'),
              (ThemeMode.light, 'Light'),
              (ThemeMode.dark, 'Dark'),
            ],
            value: s.themeMode,
            onChanged: s.setTheme,
          ),
          label('Theme'),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final p in AppPalette.values)
                Expanded(
                  child: PressScale(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      s.setPalette(p);
                    },
                    child: Column(
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          curve: Curves.easeOutCubic,
                          width: 52,
                          height: 52,
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                                width: 2,
                                color: s.palette == p
                                    ? t.gold
                                    : Colors.transparent),
                          ),
                          child: Container(
                            decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: p.tokens(dark).heroA),
                            child: s.palette == p
                                ? const Icon(Icons.check_rounded,
                                    size: 20, color: Colors.white)
                                : null,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(p.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: s.palette == p
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color:
                                    s.palette == p ? t.text : t.muted)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          label('Currency'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in _currencies)
                PressScale(
                  onTap: () => s.setCurrency(c),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    constraints:
                        const BoxConstraints(minWidth: 56, minHeight: 44),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: s.currency == c ? t.surface2 : t.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                          width: 1.5,
                          color: s.currency == c ? t.gold : t.line),
                    ),
                    child: Text(c.trim(),
                        style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: s.currency == c ? t.gold : t.text)),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------- tracking

// ------------------------------------------------------------ private vault

class _VaultPage extends StatefulWidget {
  const _VaultPage();

  @override
  State<_VaultPage> createState() => _VaultPageState();
}

class _VaultPageState extends State<_VaultPage> {
  static const _need = 5;
  int _taps = 0;
  bool _open = false;
  Timer? _reset;

  void _tap() {
    if (_open) return;
    _reset?.cancel();
    setState(() => _taps++);
    if (_taps >= _need) {
      HapticFeedback.mediumImpact();
      setState(() => _open = true);
    } else {
      HapticFeedback.selectionClick();
    }
    _reset = Timer(const Duration(milliseconds: 2600), _clear);
  }

  void _clear() {
    if (!mounted) return;
    setState(() {
      _taps = 0;
      _open = false;
    });
  }

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return _PageShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Head('Keep some money private',
              'A hidden vault inside Arthiq, with its own PIN. What you put in it never shows anywhere else in the app.'),
          const SizedBox(height: 22),
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
            decoration: BoxDecoration(
              color: t.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(
                  width: _open ? 2 : 1, color: _open ? t.gold : t.line),
            ),
            child: Column(
              children: [
                PressScale(
                  onTap: _tap,
                  child: SizedBox(
                    width: 96,
                    height: 96,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Container(
                            decoration: BoxDecoration(
                                shape: BoxShape.circle, color: t.surface2)),
                        Image.asset('assets/brand/mark.png',
                            height: 44, width: 60, fit: BoxFit.contain),
                        Positioned(
                          right: 2,
                          bottom: 2,
                          child: Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: t.surface,
                              border: Border.all(color: t.line),
                            ),
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 220),
                              child: Icon(
                                _open
                                    ? Icons.lock_open_rounded
                                    : Icons.lock_rounded,
                                key: ValueKey(_open),
                                size: 16,
                                color: _open ? t.gold : t.muted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var k = 0; k < _need; k++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: k < _taps ? t.gold : Colors.transparent,
                          border: Border.all(
                              width: 1.5, color: k < _taps ? t.gold : t.line),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Text(
                    _open
                        ? 'The vault opens. Your PIN comes next.'
                        : 'Try it: tap the logo five times.',
                    key: ValueKey(_open),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 15.5, fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(height: 4),
                Text('This is only a demo. Nothing opens here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12.5, color: t.muted)),
              ],
            ),
          ),
          const SizedBox(height: 26),
          const _VaultStep(1, 'Open it',
              'On Home, tap the Arthiq logo five times, one after another. There is no vault button anywhere.'),
          const _VaultStep(2, 'Set your PIN',
              'The first time, choose a PIN of 6 to 10 digits. You can add fingerprint unlock inside the vault.'),
          const _VaultStep(3, 'Add private money',
              'Create private accounts and entries in the vault. They stay out of your totals, charts, search, widget and exports.'),
          const _VaultStep(4, 'It locks itself',
              'The vault locks as soon as you leave it or close the app.',
              last: true),
          const SizedBox(height: 22),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
            decoration: BoxDecoration(
              color: t.surface2,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(Icons.info_outline_rounded,
                      size: 18, color: t.muted),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Keep your PIN somewhere safe, because it cannot be recovered. Google Drive and encrypted file backups include the vault, and restoring it asks for the same PIN.',
                    style:
                        TextStyle(fontSize: 13.5, height: 1.5, color: t.muted),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _VaultStep extends StatelessWidget {
  const _VaultStep(this.n, this.title, this.body, {this.last = false});
  final int n;
  final String title;
  final String body;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 30,
            child: Column(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(width: 1.5, color: t.gold),
                  ),
                  child: Text('$n',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: t.gold)),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                        width: 1.5,
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        color: t.line),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 18, top: 3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(body,
                      style:
                          TextStyle(fontSize: 14, height: 1.45, color: t.muted)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrackPage extends StatelessWidget {
  const _TrackPage({required this.pick, required this.onPick});
  final String pick;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return _PageShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _Head('How do you want to track?',
              'You can change this any time in Settings.'),
          const SizedBox(height: 26),
          _OptionCard(
            icon: Icons.edit_rounded,
            title: 'Manual only',
            body:
                'You add every entry yourself. Nothing is read from your phone.',
            selected: pick == 'manual',
            onTap: () => onPick('manual'),
          ),
          const SizedBox(height: 14),
          _OptionCard(
            icon: Icons.sms_rounded,
            title: 'SMS + manual',
            body: kSmsEnabled
                ? 'Arthiq spots bank and UPI messages on your phone. You review each one before it counts.'
                : 'This build cannot read messages. Install the SMS build to use this.',
            selected: pick == 'sms' && kSmsEnabled,
            enabled: kSmsEnabled,
            onTap: () => onPick('sms'),
          ),
          const SizedBox(height: 18),
          Text('Messages are read on your phone and never uploaded.',
              style: TextStyle(fontSize: 13.5, height: 1.5, color: t.muted)),
        ],
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.icon,
    required this.title,
    required this.body,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });
  final IconData icon;
  final String title;
  final String body;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    return Opacity(
      opacity: enabled ? 1 : 0.6,
      child: PressScale(
        onTap: enabled ? onTap : () {},
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 18, 18, 18),
          decoration: BoxDecoration(
            color: selected ? t.surface : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(width: 2, color: selected ? t.gold : t.line),
            boxShadow: selected
                ? [
                    BoxShadow(
                        color: t.gold.withValues(alpha: 0.22),
                        blurRadius: 26,
                        offset: const Offset(0, 12)),
                  ]
                : const [],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                    color: t.surface2, borderRadius: BorderRadius.circular(15)),
                child: Icon(icon, size: 24, color: t.gold),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(body,
                        style:
                            TextStyle(fontSize: 14, height: 1.45, color: t.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 22,
                height: 22,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                      width: 2, color: selected ? t.gold : t.line),
                ),
                child: selected
                    ? Center(
                        child: Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                              shape: BoxShape.circle, color: t.gold),
                        ),
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// -------------------------------------------------------------------- all set

class _DonePage extends StatefulWidget {
  const _DonePage({required this.active, required this.name});
  final bool active;
  final String name;

  @override
  State<_DonePage> createState() => _DonePageState();
}

class _DonePageState extends State<_DonePage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.forward();
  }

  @override
  void didUpdateWidget(_DonePage old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  static double _iv(double v, double a, double b) =>
      ((v - a) / (b - a)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    const headStyle = TextStyle(
        fontFamily: 'Lora',
        fontSize: 30,
        fontWeight: FontWeight.w700,
        height: 1.2,
        letterSpacing: -0.6);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        primary: false,
        padding: const EdgeInsets.fromLTRB(28, 0, 28, 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              minHeight: (box.maxHeight - 20).clamp(0.0, double.infinity)),
          child: IntrinsicHeight(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, __) {
                final textA = Curves.easeOut.transform(_iv(_c.value, 0.45, 0.75));
                final navA = Curves.easeOut.transform(_iv(_c.value, 0.65, 0.95));
                return Column(
                  children: [
                    const SizedBox(height: 28),
                    SizedBox(
                      width: 168,
                      height: 168,
                      child: CustomPaint(
                        painter: _DonePainter(
                          v: _c.value,
                          disc: t.gold,
                          ring: t.gold2.withValues(alpha: 0.55),
                          tick: t.onGold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    Opacity(
                      opacity: textA,
                      child: Transform.translate(
                        offset: Offset(0, 10 * (1 - textA)),
                        child: Column(
                          children: [
                            if (widget.name.isEmpty)
                              const Text('You are all set.',
                                  textAlign: TextAlign.center, style: headStyle)
                            else ...[
                              const Text('You are all set,',
                                  textAlign: TextAlign.center, style: headStyle),
                              Text('${widget.name}.',
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: headStyle),
                            ],
                            const SizedBox(height: 14),
                            Text('Tap the + in the middle to log your first entry.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 15, height: 1.5, color: t.muted)),
                          ],
                        ),
                      ),
                    ),
                    const Spacer(),
                    Opacity(
                      opacity: navA,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 40),
                        child: const _MiniNav(),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _DonePainter extends CustomPainter {
  _DonePainter({
    required this.v,
    required this.disc,
    required this.ring,
    required this.tick,
  });
  final double v;
  final Color disc;
  final Color ring;
  final Color tick;

  static double _iv(double v, double a, double b) =>
      ((v - a) / (b - a)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 168;
    final c = Offset(84 * k, 84 * k);

    final pop = Curves.easeOutBack.transform(_iv(v, 0.0, 0.28));
    canvas.drawCircle(c, 62 * k * pop, Paint()..color = disc);

    final sweep = Curves.easeInOut.transform(_iv(v, 0.12, 0.5));
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: 52 * k),
      -1.5707963,
      6.2831853 * sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5 * k
        ..strokeCap = StrokeCap.round
        ..color = ring,
    );

    final p = Curves.easeOut.transform(_iv(v, 0.4, 0.62));
    if (p > 0) {
      final path = Path()
        ..moveTo(60 * k, 86 * k)
        ..lineTo(77 * k, 103 * k)
        ..lineTo(109 * k, 67 * k);
      final m = path.computeMetrics().first;
      canvas.drawPath(
        m.extractPath(0, m.length * p),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 7 * k
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = tick,
      );
    }
  }

  @override
  bool shouldRepaint(_DonePainter old) => old.v != v;
}

/// A picture of the real bottom bar, using the same icons as Home.
class _MiniNav extends StatelessWidget {
  const _MiniNav();

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    Widget item(IconData icon, String label, bool on) => Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 24, color: on ? t.gold : t.muted),
              const SizedBox(height: 3),
              Text(label,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                      color: on ? t.gold : t.muted)),
            ],
          ),
        );

    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.topCenter,
      children: [
        Container(
          height: 70,
          decoration: BoxDecoration(
            color: t.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: t.line),
            boxShadow: [
              BoxShadow(
                  color: t.heroC.withValues(alpha: 0.18),
                  blurRadius: 26,
                  offset: const Offset(0, 12)),
            ],
          ),
          child: Row(
            children: [
              item(Icons.home_rounded, 'Home', true),
              item(Icons.receipt_long_rounded, 'Activity', false),
              const SizedBox(width: 64),
              item(Icons.workspace_premium_rounded, 'Assets', false),
              item(Icons.donut_large_rounded, 'Insights', false),
            ],
          ),
        ),
        Positioned(
          top: -22,
          child: Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: t.grad,
              boxShadow: [
                BoxShadow(
                    color: t.gold.withValues(alpha: 0.38),
                    blurRadius: 22,
                    offset: const Offset(0, 8)),
              ],
            ),
            child: Icon(Icons.add_rounded, color: t.onGold, size: 34),
          )
              .animate(
                  delay: 2400.ms,
                  onPlay: (c) => c.repeat(reverse: true))
              .scale(
                  begin: const Offset(1, 1),
                  end: const Offset(1.07, 1.07),
                  duration: 900.ms,
                  curve: Curves.easeInOut),
        ),
      ],
    );
  }
}
