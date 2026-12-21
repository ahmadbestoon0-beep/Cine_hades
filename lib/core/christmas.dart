import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

// ───────────────────────── colour schemes ─────────────────────────

ColorScheme _scheme({
  required Color primary,
  required Color secondary,
  required Color tertiary,
  required Color bg,
  required Color lift,
  required Color text,
  required Color dim,
}) {
  Color s(double t) => Color.lerp(bg, lift, t)!;
  Color on(Color c) => c.computeLuminance() > .35 ? Colors.black : Colors.white;
  return ColorScheme(
    brightness: Brightness.dark,
    primary: primary,
    onPrimary: on(primary),
    primaryContainer: Color.lerp(bg, primary, .35)!,
    onPrimaryContainer: Color.lerp(primary, Colors.white, .75)!,
    secondary: secondary,
    onSecondary: on(secondary),
    secondaryContainer: Color.lerp(bg, secondary, .28)!,
    onSecondaryContainer: Color.lerp(secondary, Colors.white, .7)!,
    tertiary: tertiary,
    onTertiary: on(tertiary),
    error: const Color(0xFFFF6B5B),
    onError: Colors.black,
    surface: bg,
    onSurface: text,
    onSurfaceVariant: dim,
    surfaceContainerLowest: Color.lerp(bg, Colors.black, .35)!,
    surfaceContainerLow: s(.25),
    surfaceContainer: s(.45),
    surfaceContainerHigh: s(.7),
    surfaceContainerHighest: s(1),
    outline: Color.lerp(dim, bg, .45)!,
    outlineVariant: s(.85),
    inverseSurface: text,
    onInverseSurface: bg,
    inversePrimary: Color.lerp(primary, Colors.black, .35)!,
    scrim: Colors.black,
    shadow: Colors.black,
  );
}

/// The ids of the themes that have their own colours and moving backdrop.
const fxThemeIds = {'christmas', 'heaven', 'hell', 'cyberpunk', 'aurora'};

/// Their colours (dark mode).
final Map<String, ColorScheme> fxSchemes = {
  // deep emerald, ruby red, champagne gold, midnight blue
  'christmas': _scheme(
    primary: const Color(0xFFE23B4E),
    secondary: const Color(0xFFF3DDA0),
    tertiary: const Color(0xFF2FA36B),
    bg: const Color(0xFF08111F),
    lift: const Color(0xFF17383A),
    text: const Color(0xFFFFF6E2),
    dim: const Color(0xFFC9C3AE),
  ),
  'heaven': _scheme(
    primary: const Color(0xFFFFD98A),
    secondary: const Color(0xFF9CC8FF),
    tertiary: const Color(0xFFFFC9E3),
    bg: const Color(0xFF101A33),
    lift: const Color(0xFF2E4170),
    text: const Color(0xFFFFFBF0),
    dim: const Color(0xFFC3CCE6),
  ),
  'hell': _scheme(
    primary: const Color(0xFFFF4A1C),
    secondary: const Color(0xFFFFA000),
    tertiary: const Color(0xFFD32F2F),
    bg: const Color(0xFF140505),
    lift: const Color(0xFF42120B),
    text: const Color(0xFFFFE9DD),
    dim: const Color(0xFFCFA595),
  ),
  'cyberpunk': _scheme(
    primary: const Color(0xFFFF2BD6),
    secondary: const Color(0xFF00F0FF),
    tertiary: const Color(0xFFFCEE09),
    bg: const Color(0xFF0A0614),
    lift: const Color(0xFF2C1052),
    text: const Color(0xFFEFE6FF),
    dim: const Color(0xFFB4A5D6),
  ),
  'aurora': _scheme(
    primary: const Color(0xFF3DFFB5),
    secondary: const Color(0xFF7B8CFF),
    tertiary: const Color(0xFFC47BFF),
    bg: const Color(0xFF06121A),
    lift: const Color(0xFF14404A),
    text: const Color(0xFFE6FFF6),
    dim: const Color(0xFFA6C8C0),
  ),
};

/// Kept for the first Christmas edit of theme.dart.
final ColorScheme christmasScheme = fxSchemes['christmas']!;

// ───────────────────────── the backdrop widget ─────────────────────────

/// A moving backdrop over the whole app for the themed looks (Christmas, Heaven, Hell,
/// Cyberpunk, Aurora): one painter, one ticker, no rebuilds per frame. The child keeps its place
/// in the tree whether [enabled] or not, so switching theme never resets the app's pages.
class ChristmasBackdrop extends StatefulWidget {
  const ChristmasBackdrop({super.key, required this.enabled, required this.child, this.theme = 'christmas'});
  final bool enabled;
  final String theme;
  final Widget child;

  /// True while a video plays, so nothing is drawn over it (and the ticker stops).
  static final ValueNotifier<bool> paused = ValueNotifier(false);

  @override
  State<ChristmasBackdrop> createState() => _ChristmasBackdropState();
}

class _ChristmasBackdropState extends State<ChristmasBackdrop> with SingleTickerProviderStateMixin {
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6);
    ChristmasBackdrop.paused.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(ChristmasBackdrop old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    final run = widget.enabled && !ChristmasBackdrop.paused.value;
    if (run && !_ticker.isActive) {
      _ticker.start();
    } else if (!run && _ticker.isActive) {
      _ticker.stop();
    }
  }

  @override
  void dispose() {
    ChristmasBackdrop.paused.removeListener(_sync);
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  _Base _painter(double top, double bottom) => switch (widget.theme) {
    'heaven' => _HeavenPainter(_time, top, bottom),
    'hell' => _HellPainter(_time, top, bottom),
    'cyberpunk' => _CyberPainter(_time, top, bottom),
    'aurora' => _AuroraPainter(_time, top, bottom),
    _ => _XmasPainter(_time, top, bottom),
  };

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    // (on a phone the scenery stands on top of the nav bar, not behind it)
    final bottom = MediaQuery.sizeOf(context).width < 700 ? MediaQuery.paddingOf(context).bottom + 86 : 0.0;
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        widget.child,
        if (widget.enabled)
          Positioned.fill(
            child: IgnorePointer(
              child: ValueListenableBuilder<bool>(
                valueListenable: ChristmasBackdrop.paused,
                builder: (_, paused, _) => paused
                    ? const SizedBox.shrink()
                    : RepaintBoundary(child: CustomPaint(painter: _painter(top, bottom))),
              ),
            ),
          ),
      ],
    );
  }
}

// ───────────────────────── painter basics ─────────────────────────

class _P {
  const _P(this.x, this.y, this.a, this.b, this.c);
  final double x, y, a, b, c; // random 0..1 each
}

List<_P> _make(int n, int seed) {
  final r = math.Random(seed);
  return List.generate(n, (_) => _P(r.nextDouble(), r.nextDouble(), r.nextDouble(), r.nextDouble(), r.nextDouble()));
}

abstract class _Base extends CustomPainter {
  _Base(this.time, this.topInset, this.bottom) : super(repaint: time);
  final ValueListenable<double> time;
  final double topInset;

  /// How far above the screen's bottom edge the ground is.
  final double bottom;

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

void _star4(Canvas c, Offset o, double r, Paint p) {
  final path = Path();
  for (var i = 0; i < 8; i++) {
    final a = i * math.pi / 4 - math.pi / 2;
    final rr = i.isEven ? r : r * .38;
    final x = o.dx + math.cos(a) * rr;
    final y = o.dy + math.sin(a) * rr;
    if (i == 0) {
      path.moveTo(x, y);
    } else {
      path.lineTo(x, y);
    }
  }
  path.close();
  c.drawPath(path, p);
}

void _pine(Canvas c, double x, double base, double h, Paint body, Paint snow) {
  final w = h * .5;
  for (var i = 0; i < 3; i++) {
    final top = base - h + i * h * .24;
    final bw = w * (.45 + i * .3);
    final bottom = top + h * .42;
    c.drawPath(Path()..moveTo(x, top)..lineTo(x - bw / 2, bottom)..lineTo(x + bw / 2, bottom)..close(), body);
    c.drawPath(Path()..moveTo(x, top)..lineTo(x - bw * .2, top + h * .12)..lineTo(x + bw * .2, top + h * .12)..close(), snow);
  }
  c.drawRect(Rect.fromLTWH(x - 2, base, 4, 5), body);
}

// ───────────────────────── Christmas ─────────────────────────

class _XmasPainter extends _Base {
  _XmasPainter(super.time, super.topInset, super.bottom);

  late final _sky = _make(26, 3);
  late final _flakes = _make(46, 7);
  late final _trees = _make(11, 11);
  late final _balls = _make(40, 5);

  static const _lights = [Color(0xFFE23B4E), Color(0xFFF3DDA0), Color(0xFF2FA36B), Color(0xFF6FA8FF)];

  final _paint = Paint();
  final _soft = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
  final _glow = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
  final _wire = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.4
    ..color = const Color(0xFF263238);
  final _garland = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 6
    ..color = const Color(0xE61F7A4D);
  final _garlandLight = Paint()
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 2
    ..color = const Color(0x8A7BE0A0);
  final _pineBody = Paint()..color = const Color(0x8C0B3B2B);
  final _pineSnow = Paint()..color = const Color(0xB3FFFFFF);
  final _treeBody = Paint()..color = const Color(0xE61B6B47);

  Offset _onCurve(double u, double y0, double sag, double w) {
    final x = (1 - u) * (1 - u) * -10 + 2 * (1 - u) * u * (w / 2) + u * u * (w + 10);
    final y = (1 - u) * (1 - u) * y0 + 2 * (1 - u) * u * (y0 + sag * 2) + u * u * y0;
    return Offset(x, y);
  }

  @override
  void paint(Canvas canvas, Size s) {
    final t = time.value;
    final w = s.width, h = s.height, ground = h - bottom;

    // golden stars
    for (final p in _sky) {
      final tw = math.pow(math.sin(t * 1.4 + p.b * 6.28), 2).toDouble();
      _paint.color = Color.fromRGBO(255, 224, 140, .25 + .6 * tw);
      _star4(canvas, Offset(p.x * w, topInset + 60 + p.y * h * .55), 2 + p.a * 3.2, _paint);
    }

    // winter fog along the ground
    for (var i = 0; i < 3; i++) {
      final cx = w * (.2 + .3 * i) + math.sin(t * .07 + i * 2) * 60;
      canvas.save();
      canvas.translate(cx, ground - 14 - i * 16);
      canvas.scale(2.8, 1);
      _paint.shader = ui.Gradient.radial(Offset.zero, 70, [const Color(0x24FFFFFF), const Color(0x00FFFFFF)]);
      canvas.drawCircle(Offset.zero, 70, _paint);
      canvas.restore();
      _paint.shader = null;
    }

    // snowy pines
    for (var i = 0; i < _trees.length; i++) {
      final p = _trees[i];
      _pine(canvas, (i + .5) / _trees.length * w + (p.a - .5) * 22, ground, 44 + p.b * 36, _pineBody, _pineSnow);
    }

    // two Christmas trees with blinking lights and a gold star
    for (final side in [0, 1]) {
      final x = side == 0 ? w * .11 : w * .89;
      const th = 92.0;
      for (var i = 0; i < 3; i++) {
        final top = ground - th + i * th * .26;
        final bw = th * (.36 + i * .22);
        canvas.drawPath(Path()..moveTo(x, top)..lineTo(x - bw / 2, top + th * .42)..lineTo(x + bw / 2, top + th * .42)..close(), _treeBody);
      }
      canvas.drawRect(Rect.fromLTWH(x - 3, ground, 6, 7), _pineBody);
      for (var i = 0; i < 9; i++) {
        final row = i ~/ 3, col = i % 3;
        final by = ground - th * .72 + row * th * .26;
        final bx = x + (col - 1) * (8 + row * 7.0);
        final tw = .5 + .5 * math.sin(t * 2.4 + i * 1.9 + side);
        _paint.color = _lights[(i + side) % 4].withAlpha((110 + tw * 145).round());
        canvas.drawCircle(Offset(bx, by), 2.6, _paint);
      }
      _paint.color = Color.fromRGBO(255, 214, 102, .8 + .2 * math.sin(t * 3 + side));
      _star4(canvas, Offset(x, ground - th - 6), 8, _paint);
    }

    // string lights, pine garland and hanging ornaments
    final y0 = topInset + 2;
    const sag = 20.0;
    final curve = Path()..moveTo(-10, y0)..quadraticBezierTo(w / 2, y0 + sag * 2, w + 10, y0);
    canvas.drawPath(curve, _wire);
    canvas.drawPath(curve.shift(const Offset(0, 4)), _garland);
    canvas.drawPath(curve.shift(const Offset(0, 3)), _garlandLight);
    final n = (w / 34).floor().clamp(8, 16);
    for (var i = 0; i < n; i++) {
      final o = _onCurve((i + .5) / n, y0, sag, w);
      final c = _lights[i % 4];
      final tw = .55 + .45 * math.sin(t * 2.2 + i * 1.7);
      _glow.color = c.withAlpha((tw * 120).round());
      canvas.drawCircle(Offset(o.dx, o.dy + 9), 9, _glow);
      _paint.color = c.withAlpha((150 + tw * 105).round());
      canvas.drawCircle(Offset(o.dx, o.dy + 9), 3.2, _paint);
    }
    final balls = (w / 80).floor().clamp(4, 10);
    for (var i = 0; i < balls; i++) {
      final p = _balls[i];
      final o = _onCurve((i + .5) / balls + .035, y0, sag, w);
      final len = 22 + p.a * 22;
      final sway = math.sin(t * 1.3 + i * 1.1) * 3;
      final bp = Offset(o.dx + sway, o.dy + 8 + len);
      _paint
        ..color = const Color(0x99F3DDA0)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      canvas.drawLine(Offset(o.dx, o.dy + 6), bp, _paint);
      _paint.style = PaintingStyle.fill;
      final c = _lights[(i + 1) % 4];
      _paint.color = c.withAlpha(235);
      canvas.drawCircle(bp.translate(0, 7), 7.5, _paint);
      _paint.color = const Color(0x66FFFFFF);
      canvas.drawCircle(bp.translate(-2.4, 4.6), 2.1, _paint);
      _paint.color = const Color(0xFFF3DDA0);
      canvas.drawRect(Rect.fromCenter(center: bp.translate(0, -0.3), width: 4, height: 2.4), _paint);
    }

    // soft snow, three depths
    for (var i = 0; i < _flakes.length; i++) {
      final f = _flakes[i];
      final layer = i < 22 ? 0 : (i < 38 ? 1 : 2);
      final speed = const [.025, .045, .075][layer] * (.8 + f.a * .4);
      final y = ((f.y + t * speed) % 1.0) * (h + 20) - 10;
      final x = (f.x + math.sin(t * (.4 + f.b * .8) + f.c * 6.28) * .025) * w;
      final size = const [1.2, 2.2, 3.8][layer] * (.8 + f.c * .4);
      final p = layer == 2 ? _soft : _paint;
      p.color = Color.fromRGBO(255, 255, 255, const [.35, .6, .85][layer]);
      canvas.drawCircle(Offset(x, y), size, p);
    }

    // Santa's sleigh, every minute or so, from left to right across the upper screen
    final u = ((t % 60) - 8) / 16;
    if (u >= 0 && u <= 1) _sleigh(canvas, Offset(-140 + u * (w + 280), topInset + h * .17 + math.sin(u * 6.28) * 12), t);
  }

  void _sleigh(Canvas canvas, Offset at, double t) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    // golden trail
    for (var i = 0; i < 14; i++) {
      final a = (1 - i / 14) * .5;
      _paint.color = Color.fromRGBO(255, 222, 130, a);
      canvas.drawCircle(Offset(-60 - i * 9.0, 8 + math.sin(t * 5 + i) * 3), 2.6 - i * .12, _paint);
    }
    // reindeer
    for (var d = 0; d < 2; d++) {
      final ox = 62.0 + d * 34;
      final gallop = math.sin(t * 9 + d);
      _paint.color = const Color(0xFF5A3A24);
      canvas.drawOval(Rect.fromCenter(center: Offset(ox, 6 + gallop), width: 22, height: 10), _paint);
      canvas.drawCircle(Offset(ox + 13, -1 + gallop), 4.2, _paint);
      _paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(ox - 6, 10 + gallop), Offset(ox - 9 + gallop * 3, 18), _paint);
      canvas.drawLine(Offset(ox + 6, 10 + gallop), Offset(ox + 9 - gallop * 3, 18), _paint);
      canvas.drawLine(Offset(ox + 13, -4 + gallop), Offset(ox + 10, -11 + gallop), _paint);
      canvas.drawLine(Offset(ox + 14, -4 + gallop), Offset(ox + 18, -11 + gallop), _paint);
      _paint.style = PaintingStyle.fill;
      if (d == 0) {
        _paint.color = const Color(0xFFE23B4E);
        canvas.drawCircle(Offset(ox + 17, -1 + gallop), 1.7, _paint);
      }
    }
    // harness
    _paint
      ..color = const Color(0xFFF3DDA0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    canvas.drawLine(const Offset(30, 4), const Offset(66, 6), _paint);
    _paint.style = PaintingStyle.fill;
    // sleigh body, runner and Santa
    _paint.color = const Color(0xFFB3262D);
    canvas.drawPath(
      Path()
        ..moveTo(-34, -8)
        ..quadraticBezierTo(-22, -2, -4, -2)
        ..lineTo(26, -2)
        ..quadraticBezierTo(34, -2, 38, -14)
        ..quadraticBezierTo(36, 8, 12, 10)
        ..lineTo(-28, 10)
        ..close(),
      _paint,
    );
    _paint
      ..color = const Color(0xFFF3DDA0)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawPath(Path()..moveTo(-34, 16)..lineTo(30, 16)..quadraticBezierTo(42, 16, 40, 6), _paint);
    canvas.drawLine(const Offset(-20, 10), const Offset(-20, 16), _paint);
    canvas.drawLine(const Offset(14, 10), const Offset(14, 16), _paint);
    _paint.style = PaintingStyle.fill;
    _paint.color = const Color(0xFFD7263D);
    canvas.drawCircle(const Offset(0, -9), 8, _paint);
    _paint.color = const Color(0xFFFFE0C2);
    canvas.drawCircle(const Offset(2, -19), 4.4, _paint);
    _paint.color = const Color(0xFFD7263D);
    canvas.drawPath(Path()..moveTo(-3, -21)..lineTo(8, -21)..lineTo(-2, -32)..close(), _paint);
    _paint.color = Colors.white;
    canvas.drawCircle(const Offset(-2, -32), 2, _paint);
    // gift sack
    _paint.color = const Color(0xFF8A5A2B);
    canvas.drawCircle(const Offset(-22, -6), 8, _paint);
    canvas.restore();
  }
}

// ───────────────────────── Heaven ─────────────────────────

class _HeavenPainter extends _Base {
  _HeavenPainter(super.time, super.topInset, super.bottom);

  late final _clouds = _make(6, 21);
  late final _sparks = _make(34, 22);
  final _paint = Paint();
  final _cloud = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16);

  @override
  void paint(Canvas canvas, Size s) {
    final t = time.value;
    final w = s.width, h = s.height, ground = h - bottom;

    // a halo of light from above
    _paint.shader = ui.Gradient.radial(Offset(w * .5, topInset - 30), w * .95, [const Color(0x38FFE9A8), const Color(0x00FFE9A8)]);
    canvas.drawRect(Offset.zero & s, _paint);

    // slow rays of light
    for (var i = 0; i < 6; i++) {
      final pulse = .55 + .45 * math.sin(t * .35 + i * 1.3);
      final x0 = w * (.1 + .17 * i);
      _paint.shader = ui.Gradient.linear(Offset(x0, 0), Offset(x0 - 90, h * .8), [Color.fromRGBO(255, 233, 168, .11 * pulse), const Color(0x00FFE9A8)]);
      canvas.drawPath(Path()..moveTo(x0 - 14, -10)..lineTo(x0 + 14, -10)..lineTo(x0 - 40, h * .8)..lineTo(x0 - 150, h * .8)..close(), _paint);
    }
    _paint.shader = null;

    // drifting clouds
    for (final p in _clouds) {
      final cx = ((p.x + t * (.004 + .008 * p.a)) % 1.3 - .15) * w;
      final cy = topInset + 40 + p.y * (ground - topInset - 80);
      _cloud.color = Color.fromRGBO(255, 255, 255, .07 + .05 * p.b);
      final r = 24 + p.c * 22;
      canvas.drawCircle(Offset(cx, cy), r, _cloud);
      canvas.drawCircle(Offset(cx + r * .9, cy + 4), r * .8, _cloud);
      canvas.drawCircle(Offset(cx - r * .9, cy + 6), r * .75, _cloud);
    }

    // floating gold sparkles
    for (final p in _sparks) {
      final y = ground - ((p.y + t * (.01 + .02 * p.a)) % 1) * ground;
      final x = p.x * w + math.sin(t * .8 + p.b * 6.28) * 10;
      final tw = math.pow(math.sin(t * 1.6 + p.c * 6.28), 2).toDouble();
      _paint.color = Color.fromRGBO(255, 226, 150, .25 + .65 * tw);
      _star4(canvas, Offset(x, y), 2 + p.c * 3, _paint);
    }

    // light pooling on the ground
    _paint.shader = ui.Gradient.linear(Offset(0, ground - 120), Offset(0, ground), [const Color(0x00FFF3D0), const Color(0x30FFF3D0)]);
    canvas.drawRect(Rect.fromLTRB(0, ground - 120, w, ground), _paint);
    _paint.shader = null;
  }
}

// ───────────────────────── Hell ─────────────────────────

class _HellPainter extends _Base {
  _HellPainter(super.time, super.topInset, super.bottom);

  late final _embers = _make(54, 31);
  final _paint = Paint();
  final _glow = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);

  @override
  void paint(Canvas canvas, Size s) {
    final t = time.value;
    final w = s.width, h = s.height, ground = h - bottom;
    final flicker = .8 + .2 * math.sin(t * 7) * math.sin(t * 3.1);

    // red heat rising from the ground
    _paint.shader = ui.Gradient.linear(Offset(0, ground - h * .4), Offset(0, ground), [const Color(0x00FF4A1C), Color.fromRGBO(255, 74, 28, .3 * flicker)]);
    canvas.drawRect(Rect.fromLTRB(0, ground - h * .4, w, ground), _paint);

    // flames along the ground
    final n = 14;
    final bw = w / n * 1.7;
    _paint.shader = ui.Gradient.linear(Offset(0, ground - 100), Offset(0, ground), [const Color(0x00FFC107), const Color(0x70FF4A1C)]);
    for (var i = 0; i < n; i++) {
      final x = (i + .5) / n * w;
      final fh = 34 + 54 * math.pow(math.sin(t * 2.1 + i * 1.37).abs(), 1.4).toDouble();
      final sway = math.sin(t * 3 + i) * 9;
      canvas.drawPath(
        Path()
          ..moveTo(x - bw / 2, ground)
          ..quadraticBezierTo(x - bw * .1, ground - fh * .5, x + sway, ground - fh)
          ..quadraticBezierTo(x + bw * .1, ground - fh * .5, x + bw / 2, ground)
          ..close(),
        _paint,
      );
    }
    _paint.shader = null;

    // embers
    for (final p in _embers) {
      final u = (p.y + t * (.03 + .05 * p.a)) % 1;
      final y = ground - u * ground;
      final x = p.x * w + math.sin(t * 1.5 + p.b * 6.28) * 16 * u;
      final a = (1 - u) * .9;
      final r = 1 + p.c * 2.2;
      final c = Color.lerp(const Color(0xFFFF4A1C), const Color(0xFFFFD54F), p.c)!;
      _glow.color = c.withValues(alpha: a * .4);
      canvas.drawCircle(Offset(x, y), r * 3, _glow);
      _paint.color = c.withValues(alpha: a);
      canvas.drawCircle(Offset(x, y), r, _paint);
    }
  }
}

// ───────────────────────── Cyberpunk ─────────────────────────

class _CyberPainter extends _Base {
  _CyberPainter(super.time, super.topInset, super.bottom);

  late final _rain = _make(58, 41);
  late final _blocks = _make(16, 42);
  final _paint = Paint();
  final _line = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1;
  final _neon = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.6
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2);

  static const _win = [Color(0xFF00F0FF), Color(0xFFFF2BD6), Color(0xFFFCEE09)];

  @override
  void paint(Canvas canvas, Size s) {
    final t = time.value;
    final w = s.width, h = s.height, ground = h - bottom;

    // neon haze at the top: pink to cyan
    _paint.shader = ui.Gradient.linear(Offset.zero, Offset(w, 0), [const Color(0x30FF2BD6), const Color(0x3000F0FF)]);
    canvas.drawRect(Rect.fromLTWH(0, 0, w, topInset + 100), _paint);
    _paint.shader = null;

    // city skyline on the ground
    final bw = w / _blocks.length;
    for (var i = 0; i < _blocks.length; i++) {
      final p = _blocks[i];
      final bh = 36 + p.a * 96;
      final x = i * bw;
      _paint.color = const Color(0xB3120828);
      canvas.drawRect(Rect.fromLTWH(x + 1, ground - bh, bw - 2, bh), _paint);
      if (p.b > .55) {
        _neon.color = (p.c > .5 ? const Color(0xFFFF2BD6) : const Color(0xFF00F0FF)).withValues(alpha: .55 + .35 * math.sin(t * 2 + i));
        canvas.drawLine(Offset(x + 1, ground - bh), Offset(x + bw - 1, ground - bh), _neon);
      }
      final rows = (bh / 11).floor();
      for (var r = 0; r < rows; r++) {
        for (var c = 0; c < 3; c++) {
          final k = i * 31 + r * 7 + c * 13;
          final on = math.sin(t * .6 + k) > .1;
          if (!on) continue;
          _paint.color = _win[k % 3].withValues(alpha: .5);
          canvas.drawRect(Rect.fromLTWH(x + 6 + c * (bw - 12) / 3, ground - bh + 8 + r * 11, 4, 5), _paint);
        }
      }
    }

    // rain in neon
    _line.color = const Color(0x4000F0FF);
    for (final p in _rain) {
      final y = ((p.y + t * (.5 + .6 * p.a)) % 1) * h;
      final x = (p.x + t * .01 * (p.a - .5)) % 1 * w;
      final len = 14 + p.b * 18;
      canvas.drawLine(Offset(x, y), Offset(x - len * .25, y + len), _line);
    }

    // now and then a glitch bar
    final g = t % 7;
    if (g < .16) {
      final gy = (math.sin(t * 91) * .5 + .5) * h;
      _paint.color = const Color(0x30FF2BD6);
      canvas.drawRect(Rect.fromLTWH(0, gy, w, 3), _paint);
      _paint.color = const Color(0x2600F0FF);
      canvas.drawRect(Rect.fromLTWH(6, gy + 4, w, 2), _paint);
    }
  }
}

// ───────────────────────── Aurora ─────────────────────────

class _AuroraPainter extends _Base {
  _AuroraPainter(super.time, super.topInset, super.bottom);

  late final _stars = _make(44, 51);
  final _paint = Paint();
  final _ribbon = Paint()..blendMode = BlendMode.plus;

  static const _cols = [Color(0xFF3DFFB5), Color(0xFF7B8CFF), Color(0xFFC47BFF)];

  @override
  void paint(Canvas canvas, Size s) {
    final t = time.value;
    final w = s.width, h = s.height;

    for (final p in _stars) {
      final tw = math.pow(math.sin(t * 1.2 + p.c * 6.28), 2).toDouble();
      _paint.color = Color.fromRGBO(255, 255, 255, .15 + .6 * tw);
      canvas.drawCircle(Offset(p.x * w, topInset + p.y * h * .6), .8 + p.a * 1.3, _paint);
    }

    for (var i = 0; i < 3; i++) {
      final base = topInset + h * (.07 + .07 * i);
      final top = <Offset>[];
      final low = <Offset>[];
      for (var x = 0.0; x <= w + 12; x += 12) {
        final y = base + math.sin(x * .012 + t * (.25 + .08 * i) + i * 2) * 34 + math.sin(x * .027 - t * .2) * 14;
        top.add(Offset(x, y));
        low.add(Offset(x, y + 150 + math.sin(x * .01 + t * .3 + i) * 34));
      }
      final path = Path()..moveTo(top.first.dx, top.first.dy);
      for (final o in top.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      for (final o in low.reversed) {
        path.lineTo(o.dx, o.dy);
      }
      path.close();
      _ribbon.shader = ui.Gradient.linear(Offset(0, base - 40), Offset(0, base + 200), [_cols[i].withValues(alpha: .28), _cols[i].withValues(alpha: 0)]);
      canvas.drawPath(path, _ribbon);
    }
    _ribbon.shader = null;
  }
}
