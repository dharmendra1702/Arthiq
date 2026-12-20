import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/app_theme.dart';

/// A full jar holds this many marbles when the goal is reached, so one marble
/// is always target ÷ 40, whatever the amount.
const int kJarMarbles = 40;

/// Past the target the jar keeps filling, up to this many extra marbles.
const int _kExtraMarbles = 12;

/// How many marbles a goal shows for what has been saved so far.
///
/// A marble is a fixed slice of the target. Anything saved shows at least one
/// marble, and the jar only reads as full once the target is really reached.
int marbleCountFor(double saved, double target) {
  if (target <= 0 || saved <= 0) return 0;
  final unit = target / kJarMarbles;
  if (saved >= target) {
    final extra = ((saved - target) / unit).floor();
    return math.min(kJarMarbles + extra, kJarMarbles + _kExtraMarbles);
  }
  return math.max(1, math.min(kJarMarbles - 1, (saved / unit).round()));
}

// ───────────────────────── physics ─────────────────────────

class _Marble {
  _Marble(this.x, this.y, this.variant);

  double x;
  double y;
  double vx = 0;
  double vy = 0;
  double angle = 0;
  final int variant;

  /// Seconds before the marble enters the jar (so drops arrive one by one).
  double delay = 0;

  /// Seconds since the marble started leaving; below zero while it stays.
  double dying = -1;

  bool get live => delay <= 0 && dying < 0;
}

/// A small circle-packing world: one straight-sided jar, round marbles.
/// Units: the jar is 1 wide and [h] tall; y grows downwards from the rim.
class JarWorld {
  static const double w = 1;
  static const double h = 1.25;
  static const double r = 0.079;
  static const double corner = 0.15;
  static const double gravity = 9.5;
  static const double popTime = 0.55;

  final List<_Marble> marbles = [];
  final math.Random _rnd = math.Random(11);
  int _variantSeq = 0;

  /// How long the pile has been at rest.
  double idle = 0;

  int get count => marbles.where((m) => m.dying < 0).length;

  /// Lays out [n] marbles as an already settled pile, then lets it relax for a
  /// moment so nothing looks machine-placed.
  void fill(int n) {
    marbles.clear();
    const dx = r * 2.02;
    final perRow = ((w - 2 * r) / dx).floor() + 1;
    var placed = 0;
    var row = 0;
    while (placed < n) {
      final n2 = row.isOdd ? perRow : perRow - 1;
      final x0 = (w - (n2 - 1) * dx) / 2;
      for (var i = 0; i < n2 && placed < n; i++) {
        marbles.add(_Marble(
          x0 + i * dx + (_rnd.nextDouble() - 0.5) * 0.012,
          h - r - row * dx * 0.88 - _rnd.nextDouble() * 0.01,
          _variantSeq++,
        ));
        placed++;
      }
      row++;
    }
    for (var i = 0; i < 24; i++) {
      _sub(1 / 90);
    }
    for (final m in marbles) {
      m.vx = 0;
      m.vy = 0;
    }
    idle = 0;
  }

  /// New marbles fall in from above the rim, one after another.
  void drop(int n) {
    // Marbles that are already waiting to fall keep their place in the queue.
    var queued = 0;
    for (final m in marbles) {
      if (m.delay > 0) queued++;
    }
    for (var i = 0; i < n; i++) {
      final m = _Marble(
        r + _rnd.nextDouble() * (w - 2 * r),
        -3 * r - _rnd.nextDouble() * 0.15,
        _variantSeq++,
      );
      m.delay = (queued + i) * 0.075;
      m.vy = 1.4;
      m.vx = (_rnd.nextDouble() - 0.5) * 0.7;
      marbles.add(m);
    }
    idle = 0;
  }

  /// Marbles near the top pop out of the jar and fade away.
  void pop(int n) {
    // Marbles that never entered the jar go first.
    var left = n;
    marbles.removeWhere((m) {
      if (left > 0 && m.delay > 0 && m.dying < 0) {
        left--;
        return true;
      }
      return false;
    });
    final inside = marbles.where((m) => m.live).toList()
      ..sort((a, b) => a.y.compareTo(b.y));
    for (var i = 0; i < left && i < inside.length; i++) {
      final m = inside[i];
      m.dying = 0;
      m.vy = -(3.4 + _rnd.nextDouble() * 1.8);
      m.vx = (_rnd.nextDouble() - 0.5) * 2.6;
    }
    idle = 0;
  }

  /// Advances the world; returns false once everything has come to rest.
  bool step(double dt) {
    const sub = 3;
    for (var s = 0; s < sub; s++) {
      _sub(dt / sub);
    }
    marbles.removeWhere((m) => m.dying > popTime);
    var busy = false;
    var fastest = 0.0;
    for (final m in marbles) {
      if (m.delay > 0 || m.dying >= 0) {
        busy = true;
        continue;
      }
      fastest = math.max(fastest, m.vx.abs() + m.vy.abs());
    }
    if (!busy && fastest < 0.14) {
      idle += dt;
    } else {
      idle = 0;
    }
    if (idle > 0.4) {
      for (final m in marbles) {
        m.vx = 0;
        m.vy = 0;
      }
      return false;
    }
    return true;
  }

  void _sub(double dt) {
    for (final m in marbles) {
      if (m.delay > 0) {
        m.delay -= dt;
        continue;
      }
      if (m.dying >= 0) {
        m.dying += dt;
        m.vy += gravity * dt;
        m.x += m.vx * dt;
        m.y += m.vy * dt;
        continue;
      }
      m.vy += gravity * dt;
      m.vx *= 1 - 0.15 * dt;
      m.x += m.vx * dt;
      m.y += m.vy * dt;
      m.angle += m.vx * dt / r * 0.6;
    }
    for (var it = 0; it < 4; it++) {
      _pairs();
      _walls();
    }
  }

  void _pairs() {
    const minD = 2 * r;
    final n = marbles.length;
    for (var i = 0; i < n; i++) {
      final a = marbles[i];
      if (!a.live) continue;
      for (var j = i + 1; j < n; j++) {
        final b = marbles[j];
        if (!b.live) continue;
        var dx = b.x - a.x;
        var dy = b.y - a.y;
        final d2 = dx * dx + dy * dy;
        if (d2 >= minD * minD) continue;
        if (d2 < 1e-10) {
          dx = 0.001;
          dy = -0.001;
        }
        final d = math.sqrt(dx * dx + dy * dy);
        final nx = dx / d;
        final ny = dy / d;
        final push = (minD - d) * 0.5;
        a.x -= nx * push;
        a.y -= ny * push;
        b.x += nx * push;
        b.y += ny * push;
        final vn = (b.vx - a.vx) * nx + (b.vy - a.vy) * ny;
        if (vn < 0) {
          // Hard hits bounce a little; gentle contact does not, so piles rest.
          final e = vn < -0.9 ? 0.32 : 0.0;
          final imp = -(1 + e) * vn * 0.5;
          a.vx -= imp * nx;
          a.vy -= imp * ny;
          b.vx += imp * nx;
          b.vy += imp * ny;
          final tx = -ny;
          final ty = nx;
          final vt = (b.vx - a.vx) * tx + (b.vy - a.vy) * ty;
          final f = vt * 0.05;
          a.vx += f * tx;
          a.vy += f * ty;
          b.vx -= f * tx;
          b.vy -= f * ty;
        }
      }
    }
  }

  void _walls() {
    const floor = h - r;
    for (final m in marbles) {
      if (!m.live) continue;
      if (m.x < r) {
        m.x = r;
        if (m.vx < 0) m.vx = -m.vx * 0.25;
      }
      if (m.x > w - r) {
        m.x = w - r;
        if (m.vx > 0) m.vx = -m.vx * 0.25;
      }
      if (m.y > floor) {
        m.y = floor;
        if (m.vy > 0) m.vy = m.vy > 1.2 ? -m.vy * 0.3 : 0;
        m.vx *= 0.96;
      }
      _round(m, true);
      _round(m, false);
    }
  }

  /// Keeps a marble inside the rounded bottom corner of the jar.
  void _round(_Marble m, bool left) {
    final cx = left ? corner : w - corner;
    final cy = h - corner;
    if (m.y <= cy || (left ? m.x >= cx : m.x <= cx)) return;
    final dx = m.x - cx;
    final dy = m.y - cy;
    final d = math.sqrt(dx * dx + dy * dy);
    const lim = corner - r;
    if (d <= lim || d < 1e-9) return;
    final nx = dx / d;
    final ny = dy / d;
    m.x = cx + nx * lim;
    m.y = cy + ny * lim;
    final vn = m.vx * nx + m.vy * ny;
    if (vn > 0) {
      m.vx -= 1.2 * vn * nx;
      m.vy -= 1.2 * vn * ny;
    }
  }
}

// ───────────────────────── look ─────────────────────────

/// The shaders for one goal colour: a few slightly different marbles.
class _MarbleKit {
  _MarbleKit(Color base) : color = base {
    for (var k = 0; k < variants; k++) {
      final hsl = HSLColor.fromColor(base);
      final hue = (hsl.hue + ((k * 37) % 5 - 2) * 7 + 360) % 360;
      final light = (hsl.lightness + ((k * 53) % 4 - 1.5) * 0.04)
          .clamp(0.30, 0.68)
          .toDouble();
      final tone = hsl.withHue(hue).withLightness(light).toColor();
      final toneHsl = HSLColor.fromColor(tone);
      final hi = toneHsl
          .withLightness((toneHsl.lightness + 0.3).clamp(0.0, 0.92).toDouble())
          .toColor();
      final lo = toneHsl
          .withLightness((toneHsl.lightness - 0.24).clamp(0.08, 1.0).toDouble())
          .toColor();
      shaders.add(_shader(hi, tone, lo));
      lights.add(hi);
      darks.add(lo);
    }
  }

  static const int variants = 8;
  final Color color;
  final List<Shader> shaders = [];
  final List<Color> lights = [];
  final List<Color> darks = [];

  static Shader _shader(Color hi, Color mid, Color lo) =>
      RadialGradient(
        center: const Alignment(-0.34, -0.4),
        radius: 1.05,
        colors: [hi, mid, lo],
        stops: const [0.0, 0.52, 1.0],
      ).createShader(Rect.fromCircle(center: Offset.zero, radius: JarWorld.r));
}

/// A glass jar that fills with marbles as the saved amount grows.
///
/// [count] is the number of marbles that should be inside. When it goes up the
/// new marbles fall in from the top; when it goes down they pop out.
class GoalJar extends StatefulWidget {
  const GoalJar({
    super.key,
    required this.count,
    required this.color,
    this.dropZone = 0.0,
    this.animate = true,
  });

  final int count;
  final Color color;

  /// Room above the rim, in jar widths, for marbles that are falling in.
  final double dropZone;
  final bool animate;

  @override
  State<GoalJar> createState() => _GoalJarState();
}

class _GoalJarState extends State<GoalJar> with SingleTickerProviderStateMixin {
  final JarWorld _world = JarWorld();
  final ValueNotifier<int> _tick = ValueNotifier<int>(0);
  late final Ticker _ticker;
  late _MarbleKit _kit;
  Duration _last = Duration.zero;
  int _shown = 0;

  @override
  void initState() {
    super.initState();
    _kit = _MarbleKit(widget.color);
    _ticker = createTicker(_onTick);
    _world.fill(widget.count);
    _shown = widget.count;
  }

  @override
  void didUpdateWidget(GoalJar old) {
    super.didUpdateWidget(old);
    if (old.color != widget.color) _kit = _MarbleKit(widget.color);
    if (widget.count == _shown) return;
    final still =
        !widget.animate || MediaQuery.disableAnimationsOf(context);
    if (still) {
      _world.fill(widget.count);
      _tick.value++;
    } else if (widget.count > _shown) {
      _world.drop(widget.count - _shown);
      _wake();
    } else {
      _world.pop(_shown - widget.count);
      _wake();
    }
    _shown = widget.count;
  }

  void _wake() {
    _world.idle = 0;
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final dt =
        ((elapsed - _last).inMicroseconds / 1e6).clamp(0.001, 0.033).toDouble();
    _last = elapsed;
    final moving = _world.step(dt);
    _tick.value++;
    if (!moving) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _tick.dispose();
    super.dispose();
  }

  static const double _pad = 0.1;
  static const double _lip = 0.08;

  @override
  Widget build(BuildContext context) {
    final t = context.t;
    final dz = widget.dropZone;
    final ratio = (1 + 2 * _pad) / (dz + _lip + JarWorld.h + _pad);
    final dark = t.bg.computeLuminance() < 0.25;
    return AspectRatio(
      aspectRatio: ratio,
      child: RepaintBoundary(
        child: CustomPaint(
          isComplex: true,
          painter: _JarPainter(
            world: _world,
            kit: _kit,
            dark: dark,
            ink: t.text,
            dropZone: dz,
            repaint: _tick,
          ),
        ),
      ),
    );
  }
}

class _JarPainter extends CustomPainter {
  _JarPainter({
    required this.world,
    required this.kit,
    required this.dark,
    required this.ink,
    required this.dropZone,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final JarWorld world;
  final _MarbleKit kit;
  final bool dark;
  final Color ink;
  final double dropZone;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = _GoalJarState._pad;
    const lip = _GoalJarState._lip;
    const h = JarWorld.h;
    final lw = 1 + 2 * pad;
    final lh = dropZone + lip + h + pad;
    final sc = math.min(size.width / lw, size.height / lh);
    final ox = (size.width - lw * sc) / 2;
    final oy = (size.height - lh * sc) / 2;

    canvas.save();
    canvas.translate(ox + pad * sc, oy + (dropZone + lip) * sc);
    canvas.scale(sc);

    final glass = dark ? Colors.white : ink;
    final shadow = ink;

    // Contact shadow on the table.
    for (var i = 0; i < 3; i++) {
      canvas.drawOval(
        Rect.fromCenter(
            center: const Offset(0.5, h + 0.05),
            width: 1.18 - i * 0.14,
            height: 0.12 - i * 0.025),
        Paint()..color = shadow.withValues(alpha: 0.05 + i * 0.03),
      );
    }

    final inner = RRect.fromLTRBAndCorners(0, 0, 1, h,
        bottomLeft: const Radius.circular(JarWorld.corner),
        bottomRight: const Radius.circular(JarWorld.corner));
    final outer = RRect.fromLTRBAndCorners(-0.05, -0.02, 1.05, h + 0.055,
        bottomLeft: const Radius.circular(JarWorld.corner + 0.05),
        bottomRight: const Radius.circular(JarWorld.corner + 0.05));

    // The back of the glass, a faint tint of the goal colour.
    canvas.drawRRect(
        inner, Paint()..color = kit.color.withValues(alpha: dark ? 0.07 : 0.06));

    _marbles(canvas);

    // The front of the glass: a ring around the inside, so marbles look held.
    final wall = Path()
      ..fillType = PathFillType.evenOdd
      ..addRRect(outer)
      ..addRRect(inner);
    canvas.drawPath(
      wall,
      Paint()
        ..shader = LinearGradient(
          colors: [
            glass.withValues(alpha: dark ? 0.20 : 0.16),
            glass.withValues(alpha: dark ? 0.08 : 0.06),
            glass.withValues(alpha: dark ? 0.18 : 0.14),
          ],
        ).createShader(const Rect.fromLTWH(-0.05, 0, 1.1, h)),
    );
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.014
      ..color = glass.withValues(alpha: dark ? 0.42 : 0.34);
    canvas.drawRRect(outer, line);
    canvas.drawRRect(
        inner, line..color = glass.withValues(alpha: dark ? 0.22 : 0.2));

    // Rim.
    final rim = RRect.fromLTRBR(-0.07, -0.085, 1.07, 0.012, const Radius.circular(0.03));
    canvas.drawRRect(
        rim, Paint()..color = glass.withValues(alpha: dark ? 0.16 : 0.12));
    canvas.drawRRect(
        rim,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.014
          ..color = glass.withValues(alpha: dark ? 0.46 : 0.38));

    // Light on the glass.
    final shine = Colors.white.withValues(alpha: dark ? 0.34 : 0.7);
    canvas.drawRRect(
      RRect.fromLTRBR(-0.012, 0.16, 0.034, h * 0.74, const Radius.circular(0.02)),
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [shine, shine.withValues(alpha: 0)],
        ).createShader(Rect.fromLTWH(-0.012, 0.16, 0.05, h * 0.6)),
    );
    canvas.drawRRect(
      RRect.fromLTRBR(0.962, 0.24, 0.988, 0.62, const Radius.circular(0.014)),
      Paint()..color = Colors.white.withValues(alpha: dark ? 0.16 : 0.36),
    );
    canvas.restore();
  }

  void _marbles(Canvas canvas) {
    const r = JarWorld.r;
    final body = Paint()..isAntiAlias = true;
    final swirl = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = r * 0.2;
    final spec = Paint()..color = Colors.white.withValues(alpha: 0.78);
    final edge = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.07;
    for (final m in world.marbles) {
      if (m.delay > 0) continue;
      final k = m.variant % _MarbleKit.variants;
      final double fade = m.dying >= 0
          ? (1 - m.dying / JarWorld.popTime).clamp(0.0, 1.0).toDouble()
          : 1.0;
      canvas.save();
      if (fade < 1) {
        canvas.saveLayer(
          Rect.fromCircle(center: Offset(m.x, m.y), radius: r * 1.6),
          Paint()..color = Colors.white.withValues(alpha: fade),
        );
      }
      canvas.translate(m.x, m.y);
      if (m.dying >= 0) canvas.scale(1 + 0.3 * (m.dying / JarWorld.popTime));
      body.shader = kit.shaders[k];
      canvas.drawCircle(Offset.zero, r, body);
      canvas.save();
      canvas.rotate(m.angle);
      swirl.color = kit.lights[k].withValues(alpha: 0.42);
      canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: r * 0.6), 0.5,
          2.0, false, swirl);
      swirl.color = kit.darks[k].withValues(alpha: 0.3);
      canvas.drawArc(Rect.fromCircle(center: Offset.zero, radius: r * 0.36),
          3.7, 1.5, false, swirl);
      canvas.restore();
      edge.color = kit.darks[k].withValues(alpha: 0.35);
      canvas.drawCircle(Offset.zero, r * 0.97, edge);
      canvas.drawCircle(Offset(-r * 0.36, -r * 0.4), r * 0.2, spec);
      canvas.drawCircle(Offset(r * 0.3, r * 0.42), r * 0.07,
          Paint()..color = Colors.white.withValues(alpha: 0.35));
      if (fade < 1) canvas.restore();
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_JarPainter old) =>
      old.kit != kit ||
      old.dark != dark ||
      old.ink != ink ||
      old.dropZone != dropZone;
}
