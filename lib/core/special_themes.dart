import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'christmas.dart' show ChristmasBackdrop;

/// The special looks: a living scene behind the whole app — liquid glass, a neon
/// cyberpunk city, aurora skies, drifting sakura, a starfield — turned on and off
/// with the theme. The painter sits under everything (never over a control), and
/// the page goes transparent beneath it (theme.dart), so the scene is the
/// background; the theme's own colours still dress every surface above it.
const specialThemeIds = {'liquid-glass', 'neon-cyberpunk', 'aurora-sky', 'sakura-drift', 'starfield'};

class SpecialBackdrop extends StatefulWidget {
  const SpecialBackdrop({super.key, required this.enabled, required this.theme, required this.child});

  final bool enabled;
  final String theme;
  final Widget child;

  @override
  State<SpecialBackdrop> createState() => _SpecialBackdropState();
}

class _SpecialBackdropState extends State<SpecialBackdrop> with SingleTickerProviderStateMixin {
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker;
  bool _dark = true;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((elapsed) => _time.value = elapsed.inMicroseconds / 1000000);
    ChristmasBackdrop.paused.addListener(_sync);
  }

  @override
  void didUpdateWidget(SpecialBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.theme != widget.theme) _sync();
  }

  void _sync() {
    final shouldRun = widget.enabled && _dark && !ChristmasBackdrop.paused.value;
    if (shouldRun && !_ticker.isActive) {
      _ticker.start();
    } else if (!shouldRun && _ticker.isActive) {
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

  @override
  Widget build(BuildContext context) {
    _dark = Theme.of(context).brightness == Brightness.dark;
    _sync();
    final show = widget.enabled && _dark;
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        if (show)
          Positioned.fill(
            child: IgnorePointer(
              child: RepaintBoundary(child: CustomPaint(painter: _SpecialPainter(_time, widget.theme))),
            ),
          ),
        widget.child,
      ],
    );
  }
}

class _P {
  const _P(this.x, this.y, this.a, this.b, this.c);

  final double x, y, a, b, c;
}

List<_P> _ps(int n, int seed) {
  final r = math.Random(seed);
  return List.generate(n, (_) => _P(r.nextDouble(), r.nextDouble(), r.nextDouble(), r.nextDouble(), r.nextDouble()));
}

class _SpecialPainter extends CustomPainter {
  _SpecialPainter(this.time, this.theme) : super(repaint: time);

  final ValueListenable<double> time;
  final String theme;

  late final _stars = _ps(90, 11);
  late final _petals = _ps(46, 22);
  late final _rain = _ps(80, 33);
  late final _blobs = _ps(8, 44);

  final Paint _p = Paint();

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final w = size.width, h = size.height;
    switch (theme) {
      case 'liquid-glass':
        _base(canvas, w, h, const Color(0xFF0B1B30), const Color(0xFF0A0A1E));
        _glass(canvas, w, h, t);
      case 'neon-cyberpunk':
        _base(canvas, w, h, const Color(0xFF0D0221), const Color(0xFF03000A));
        _cyber(canvas, w, h, t);
      case 'aurora-sky':
        _base(canvas, w, h, const Color(0xFF03101F), const Color(0xFF02060F));
        _aurora(canvas, w, h, t);
      case 'sakura-drift':
        _base(canvas, w, h, const Color(0xFF200D1C), const Color(0xFF0E0510));
        _sakura(canvas, w, h, t);
      case 'starfield':
        _base(canvas, w, h, const Color(0xFF02030A), const Color(0xFF040614));
        _starfield(canvas, w, h, t);
    }
  }

  void _base(Canvas canvas, double w, double h, Color top, Color bottom) {
    _p
      ..shader = ui_Gradient(top, bottom, h)
      ..blendMode = BlendMode.srcOver
      ..maskFilter = null;
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), _p);
    _p.shader = null;
  }

  // (a shader instead of a fresh LinearGradient each frame is the same object;
  //  kept as a tiny factory so the call sites read plainly)
  Shader ui_Gradient(Color top, Color bottom, double h) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [top, bottom],
      ).createShader(Rect.fromLTWH(0, 0, 1, h));

  /// Liquid glass: slow colour blobs drifting under frosted, translucent surfaces.
  void _glass(Canvas canvas, double w, double h, double t) {
    const colors = [Color(0xFF38BDF8), Color(0xFFA78BFA), Color(0xFFF472B6), Color(0xFF2DD4BF), Color(0xFF60A5FA), Color(0xFFFBBF24)];
    _p
      ..blendMode = BlendMode.srcOver
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 55);
    for (var i = 0; i < _blobs.length; i++) {
      final b = _blobs[i];
      final cx = (b.x + .07 * math.sin(t * (.11 + b.a * .07) + b.b * 6.28)) * w;
      final cy = (b.y + .07 * math.cos(t * (.09 + b.c * .06) + b.a * 6.28)) * h;
      final r = w * (.20 + b.c * .16);
      _p.color = colors[i % colors.length].withValues(alpha: .5);
      canvas.drawCircle(Offset(cx, cy), r, _p);
    }
    _p
      ..maskFilter = null
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.center,
        colors: [Color(0x1AFFFFFF), Color(0x00FFFFFF)],
      ).createShader(Rect.fromLTWH(0, 0, w, h * .4));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h * .4), _p);
    _p.shader = null;
  }

  /// Cyberpunk nights: a neon grid running to a horizon, rain, and city glows.
  void _cyber(Canvas canvas, double w, double h, double t) {
    void glow(double x, double y, double r, Color c, double a) {
      _p
        ..color = c.withValues(alpha: a)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 45);
      canvas.drawCircle(Offset(x, y), r, _p);
    }

    glow(w * .16, h * .12, w * .34, const Color(0xFFFF2BD6), .30);
    glow(w * .86, h * .78, w * .36, const Color(0xFF00E5FF), .26);
    _p.maskFilter = null;

    final horizon = h * .62;
    _p
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1;
    // the floor lines, running toward the viewer
    for (var i = -12; i <= 12; i++) {
      if (i == 0) continue;
      _p.color = (i.isEven ? const Color(0xFF00E5FF) : const Color(0xFFFF2BD6)).withValues(alpha: .4);
      canvas.drawLine(Offset(w / 2 + i * 7, horizon), Offset(w / 2 + i * w * .085, h), _p);
    }
    // the cross lines, rushing outward
    for (var k = 0; k < 11; k++) {
      final p = (k + (t * .55) % 1) / 11;
      final y = horizon + (h - horizon) * p * p;
      _p.color = const Color(0xFFFF2BD6).withValues(alpha: .18 + p * .35);
      canvas.drawLine(Offset(0, y), Offset(w, y), _p);
    }
    canvas.drawLine(Offset(0, horizon), Offset(w, horizon), _p);
    // rain
    _p.strokeWidth = 1.2;
    for (final r in _rain) {
      final x = r.x * w;
      final y = ((r.y + t * (.55 + r.a * .5)) % 1.12 - .06) * h;
      _p.color = const Color(0xFFBDEFFF).withValues(alpha: .16 + r.b * .2);
      canvas.drawLine(Offset(x, y), Offset(x - 2.5, y + 13 + r.c * 14), _p);
    }
    _p.style = PaintingStyle.fill;
  }

  /// Aurora sky: slow curtains of light over twinkling stars.
  void _aurora(Canvas canvas, double w, double h, double t) {
    _p
      ..blendMode = BlendMode.srcOver
      ..style = PaintingStyle.fill;
    for (final s in _stars) {
      final tw = .25 + .75 * (0.5 + 0.5 * math.sin(t * (1 + s.a * 2) + s.b * 6.28));
      _p.color = Colors.white.withValues(alpha: .55 * tw * s.c);
      canvas.drawCircle(Offset(s.x * w, s.y * h * .85), .8 + s.a * 1.3, _p);
    }
    const bands = [Color(0xFF3DFFB5), Color(0xFF2DD4BF), Color(0xFFA78BFA)];
    _p.blendMode = BlendMode.plus;
    for (var r = 0; r < 3; r++) {
      final baseY = h * (.16 + r * .11);
      final amp = 22 + r * 9;
      final band = h * (.16 + r * .02);
      final path = Path()..moveTo(-10, baseY);
      for (var i = 0; i <= 12; i++) {
        final x = w * i / 12;
        final y = baseY + math.sin(x * .004 + t * .6 + r * 2.1) * amp + math.sin(x * .011 - t * .9 + r) * amp * .45;
        path.lineTo(x, y);
      }
      for (var i = 12; i >= 0; i--) {
        final x = w * i / 12;
        final y = baseY + band + math.sin(x * .004 + t * .6 + r * 2.1) * amp + math.sin(x * .011 - t * .9 + r) * amp * .45;
        path.lineTo(x, y);
      }
      path.close();
      final c = bands[r];
      _p.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [c.withValues(alpha: 0), c.withValues(alpha: .5), c.withValues(alpha: 0)],
      ).createShader(Rect.fromLTWH(0, baseY - 30, w, band + 60));
      canvas.drawPath(path, _p);
    }
    _p
      ..blendMode = BlendMode.srcOver
      ..shader = null;
  }

  /// Sakura drift: petals falling and fluttering on a warm dusk glow.
  void _sakura(Canvas canvas, double w, double h, double t) {
    _p
      ..blendMode = BlendMode.srcOver
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40)
      ..color = const Color(0xFFFF8FAB).withValues(alpha: .22);
    canvas.drawCircle(Offset(w * .82, h * .1), w * .3, _p);
    _p.maskFilter = null;
    const shades = [Color(0xFFFFB7C5), Color(0xFFFFC9D4), Color(0xFFF9A8C4), Color(0xFFFF8FAB)];
    for (var i = 0; i < _petals.length; i++) {
      final p = _petals[i];
      final y = ((p.y + t * (.028 + p.a * .03)) % 1.18 - .09) * h;
      final x = (p.x + .012 * math.sin(t * 1.2 + p.b * 6.28)) * w;
      final s = 5.5 + p.c * 5;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(math.sin(t * (1.1 + p.a) + p.b * 6.28) * .9 + t * (p.a - .5) * .7);
      _p.color = shades[i % shades.length].withValues(alpha: .5 + p.d * .4);
      canvas.drawOval(Rect.fromCenter(center: Offset.zero, width: s, height: s * 1.45), _p);
      canvas.restore();
    }
  }

  /// Starfield: layered stars drifting past, and the odd shooting star.
  void _starfield(Canvas canvas, double w, double h, double t) {
    _p
      ..blendMode = BlendMode.srcOver
      ..style = PaintingStyle.fill;
    for (var layer = 0; layer < 3; layer++) {
      final depth = layer + 1;
      final take = 30 + layer * 25;
      for (var i = 0; i < take && i < _stars.length; i++) {
        final s = _stars[(i + layer * 30) % _stars.length];
        final x = (((s.x - t * .0016 * depth) % 1) + 1) % 1 * w;
        final tw = .35 + .65 * (0.5 + 0.5 * math.sin(t * (1.5 + s.a * 2.5) + s.b * 6.28));
        _p.color = Colors.white.withValues(alpha: .8 * tw);
        canvas.drawCircle(Offset(x, s.y * h), .7 + depth * .55 + s.c * .5, _p);
      }
    }
    final cycle = t % 9;
    if (cycle < 1.15) {
      final p = cycle / 1.15;
      final head = Offset(w * (.78 - .4 * p), h * (.12 + .24 * p));
      final tail = Offset(head.dx + w * .16, head.dy - h * .1);
      final fade = (1 - p) * (p < .12 ? p / .12 : 1.0);
      _p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(
          begin: Alignment.centerRight,
          end: Alignment.centerLeft,
          colors: [Colors.white.withValues(alpha: .9 * fade), Colors.white.withValues(alpha: 0)],
        ).createShader(Rect.fromPoints(head, tail));
      canvas.drawLine(tail, head, _p);
      _p
        ..style = PaintingStyle.fill
        ..shader = null
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
        ..color = Colors.white.withValues(alpha: .8 * fade);
      canvas.drawCircle(head, 3, _p);
      _p.maskFilter = null;
    }
  }
}
