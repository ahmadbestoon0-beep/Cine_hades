import 'package:flutter/foundation.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

// ═══════════════════════════════════════════════════════════════
// CINEHADES — CHRISTMAS WONDERLAND
// Complete standalone Christmas theme.
// ═══════════════════════════════════════════════════════════════

// ───────────────────────── COLOUR SCHEME ───────────────────────

ColorScheme _christmasScheme() {
  const bg = Color(0xFF071321);
  const primary = Color(0xFFE53950);
  const gold = Color(0xFFFFD98A);
  const green = Color(0xFF279B65);

  return ColorScheme(
    brightness: Brightness.dark,
    primary: primary,
    onPrimary: Colors.white,
    primaryContainer: const Color(0xFF672332),
    onPrimaryContainer: const Color(0xFFFFDDE1),
    secondary: gold,
    onSecondary: const Color(0xFF30200A),
    secondaryContainer: const Color(0xFF55401D),
    onSecondaryContainer: const Color(0xFFFFE7B0),
    tertiary: green,
    onTertiary: Colors.white,
    error: const Color(0xFFFF6B5B),
    onError: Colors.black,
    surface: bg,
    onSurface: const Color(0xFFFFF7E8),
    onSurfaceVariant: const Color(0xFFBFC8D2),
    surfaceContainerLowest: const Color(0xFF030A12),
    surfaceContainerLow: const Color(0xFF0C1B2B),
    surfaceContainer: const Color(0xFF112638),
    surfaceContainerHigh: const Color(0xFF193448),
    surfaceContainerHighest: const Color(0xFF234156),
    outline: const Color(0xFF536477),
    outlineVariant: const Color(0xFF34495B),
    inverseSurface: const Color(0xFFFFF7E8),
    onInverseSurface: bg,
    inversePrimary: const Color(0xFF9D283B),
    scrim: Colors.black,
    shadow: Colors.black,
  );
}

const fxThemeIds = {'christmas'};

final Map<String, ColorScheme> fxSchemes = {
  'christmas': _christmasScheme(),
  'midnight-gold': _midnightGoldScheme(),
  'emerald-velvet': _emeraldVelvetScheme(),
  'solar-ember': _solarEmberScheme(),
  'arctic-aurora': _arcticAuroraScheme(),
  'royal-amethyst': _royalAmethystScheme(),
  'liquid-glass': _fx(
    primary: const Color(0xFF67E8F9),
    onPrimary: const Color(0xFF083344),
    primaryContainer: const Color(0x3367E8F9),
    onPrimaryContainer: const Color(0xFFE0F7FF),
    secondary: const Color(0xFFC4B5FD),
    onSecondary: const Color(0xFF2E1065),
    secondaryContainer: const Color(0x33C4B5FD),
    onSecondaryContainer: const Color(0xFFF1EBFF),
    tertiary: const Color(0xFFF9A8D4),
    onTertiary: const Color(0xFF500724),
    bg: const Color(0xFF0A1420),
    lowest: const Color(0x14FFFFFF),
    low: const Color(0x1FFFFFFF),
    surface: const Color(0x26FFFFFF),
    high: const Color(0x33FFFFFF),
    highest: const Color(0x40FFFFFF),
    onSurface: const Color(0xFFFFFFFF),
    onSurfaceVariant: const Color(0xFFD7E3F0),
    outline: const Color(0x59FFFFFF),
    outlineVariant: const Color(0x33FFFFFF),
  ),
  'neon-cyberpunk': _fx(
    primary: const Color(0xFFFF2BD6),
    onPrimary: const Color(0xFF2B0023),
    primaryContainer: const Color(0xFF5C0A4E),
    onPrimaryContainer: const Color(0xFFFFD9F6),
    secondary: const Color(0xFF00E5FF),
    onSecondary: const Color(0xFF00222B),
    secondaryContainer: const Color(0xFF0A3D4A),
    onSecondaryContainer: const Color(0xFFC8F7FF),
    tertiary: const Color(0xFFFFE14D),
    onTertiary: const Color(0xFF3A2E00),
    bg: const Color(0xFF07020F),
    lowest: const Color(0xFF030008),
    low: const Color(0xFF0A0318),
    surface: const Color(0xFF120826),
    high: const Color(0xFF1B1038),
    highest: const Color(0xFF251547),
    onSurface: const Color(0xFFF6EFFF),
    onSurfaceVariant: const Color(0xFFB9A8E8),
    outline: const Color(0xFF5B3A8C),
    outlineVariant: const Color(0xFF2E1C52),
  ),
  'aurora-sky': _fx(
    primary: const Color(0xFF3DFFB5),
    onPrimary: const Color(0xFF02271A),
    primaryContainer: const Color(0xFF0B4A34),
    onPrimaryContainer: const Color(0xFFC9FFE9),
    secondary: const Color(0xFF7DD3FC),
    onSecondary: const Color(0xFF082F49),
    secondaryContainer: const Color(0xFF123A56),
    onSecondaryContainer: const Color(0xFFD6F0FF),
    tertiary: const Color(0xFFC084FC),
    onTertiary: const Color(0xFF2E1065),
    bg: const Color(0xFF04101E),
    lowest: const Color(0xFF020A14),
    low: const Color(0xFF061626),
    surface: const Color(0xFF0A1F33),
    high: const Color(0xFF11293F),
    highest: const Color(0xFF18334D),
    onSurface: const Color(0xFFEAF6FF),
    onSurfaceVariant: const Color(0xFF9FBED4),
    outline: const Color(0xFF46657F),
    outlineVariant: const Color(0xFF22364A),
  ),
  'sakura-drift': _fx(
    primary: const Color(0xFFFF8FAB),
    onPrimary: const Color(0xFF3D0A1A),
    primaryContainer: const Color(0xFF5E2338),
    onPrimaryContainer: const Color(0xFFFFE0E8),
    secondary: const Color(0xFFFFC9D4),
    onSecondary: const Color(0xFF4A1224),
    secondaryContainer: const Color(0xFF4A2233),
    onSecondaryContainer: const Color(0xFFFFEAF0),
    tertiary: const Color(0xFFF9A8D4),
    onTertiary: const Color(0xFF500724),
    bg: const Color(0xFF160A12),
    lowest: const Color(0xFF0C050A),
    low: const Color(0xFF120811),
    surface: const Color(0xFF1D0F1B),
    high: const Color(0xFF2A1626),
    highest: const Color(0xFF381E33),
    onSurface: const Color(0xFFFFF0F3),
    onSurfaceVariant: const Color(0xFFC9A3B2),
    outline: const Color(0xFF6E4256),
    outlineVariant: const Color(0xFF3A2230),
  ),
  'starfield': _fx(
    primary: const Color(0xFFA5B4FC),
    onPrimary: const Color(0xFF1E1B4B),
    primaryContainer: const Color(0xFF2E2A6E),
    onPrimaryContainer: const Color(0xFFE0E7FF),
    secondary: const Color(0xFF93C5FD),
    onSecondary: const Color(0xFF172554),
    secondaryContainer: const Color(0xFF1E3A5F),
    onSecondaryContainer: const Color(0xFFDBEAFE),
    tertiary: const Color(0xFFFDE68A),
    onTertiary: const Color(0xFF451A03),
    bg: const Color(0xFF03040A),
    lowest: const Color(0xFF010208),
    low: const Color(0xFF05070F),
    surface: const Color(0xFF090C1A),
    high: const Color(0xFF101527),
    highest: const Color(0xFF181E36),
    onSurface: const Color(0xFFEEF2FF),
    onSurfaceVariant: const Color(0xFFA3AAC9),
    outline: const Color(0xFF4A5170),
    outlineVariant: const Color(0xFF252B45),
  ),
};

final ColorScheme christmasScheme = fxSchemes['christmas']!;

/// A full dark scheme from its own palette: the page, its container ladder, and the
/// accent family. The five looks added with the second theme set.
ColorScheme _fx({
  required Color primary,
  required Color onPrimary,
  required Color primaryContainer,
  required Color onPrimaryContainer,
  required Color secondary,
  required Color onSecondary,
  required Color secondaryContainer,
  required Color onSecondaryContainer,
  required Color tertiary,
  required Color onTertiary,
  required Color bg,
  required Color lowest,
  required Color low,
  required Color surface,
  required Color high,
  required Color highest,
  required Color onSurface,
  required Color onSurfaceVariant,
  required Color outline,
  required Color outlineVariant,
}) => ColorScheme(
  brightness: Brightness.dark,
  primary: primary,
  onPrimary: onPrimary,
  primaryContainer: primaryContainer,
  onPrimaryContainer: onPrimaryContainer,
  secondary: secondary,
  onSecondary: onSecondary,
  secondaryContainer: secondaryContainer,
  onSecondaryContainer: onSecondaryContainer,
  tertiary: tertiary,
  onTertiary: onTertiary,
  error: const Color(0xFFFF6B5B),
  onError: Colors.black,
  surface: bg,
  onSurface: onSurface,
  onSurfaceVariant: onSurfaceVariant,
  surfaceContainerLowest: lowest,
  surfaceContainerLow: low,
  surfaceContainer: surface,
  surfaceContainerHigh: high,
  surfaceContainerHighest: highest,
  outline: outline,
  outlineVariant: outlineVariant,
  inverseSurface: onSurface,
  onInverseSurface: bg,
  inversePrimary: primary,
  scrim: Colors.black,
  shadow: Colors.black,
);

ColorScheme _midnightGoldScheme() => _fx(
  primary: const Color(0xFFE8B44A),
  onPrimary: const Color(0xFF1A1206),
  primaryContainer: const Color(0xFF4A3410),
  onPrimaryContainer: const Color(0xFFFFE9BD),
  secondary: const Color(0xFFE5C878),
  onSecondary: const Color(0xFF241A05),
  secondaryContainer: const Color(0xFF3E3016),
  onSecondaryContainer: const Color(0xFFF7E8C3),
  tertiary: const Color(0xFF7A5CFF),
  onTertiary: Colors.white,
  bg: const Color(0xFF05070E),
  lowest: const Color(0xFF030409),
  low: const Color(0xFF070A12),
  surface: const Color(0xFF0A0D17),
  high: const Color(0xFF121728),
  highest: const Color(0xFF1A2036),
  onSurface: const Color(0xFFF5F0E1),
  onSurfaceVariant: const Color(0xFFA9A48F),
  outline: const Color(0xFF5A5648),
  outlineVariant: const Color(0xFF2C2A20),
);

ColorScheme _emeraldVelvetScheme() => _fx(
  primary: const Color(0xFF2BD9A4),
  onPrimary: const Color(0xFF032117),
  primaryContainer: const Color(0xFF0C3B2C),
  onPrimaryContainer: const Color(0xFFB9F5DE),
  secondary: const Color(0xFFD4AF6A),
  onSecondary: const Color(0xFF211A05),
  secondaryContainer: const Color(0xFF3A3117),
  onSecondaryContainer: const Color(0xFFF3E5C0),
  tertiary: const Color(0xFF57C4AD),
  onTertiary: const Color(0xFF03211A),
  bg: const Color(0xFF040D09),
  lowest: const Color(0xFF020805),
  low: const Color(0xFF060F0B),
  surface: const Color(0xFF081510),
  high: const Color(0xFF0F2019),
  highest: const Color(0xFF16281F),
  onSurface: const Color(0xFFEAF6EF),
  onSurfaceVariant: const Color(0xFF93B3A4),
  outline: const Color(0xFF3E5A4C),
  outlineVariant: const Color(0xFF21362B),
);

ColorScheme _solarEmberScheme() => _fx(
  primary: const Color(0xFFFF7A2F),
  onPrimary: const Color(0xFF2A1002),
  primaryContainer: const Color(0xFF5A2A0E),
  onPrimaryContainer: const Color(0xFFFFE3C9),
  secondary: const Color(0xFFE8B44A),
  onSecondary: const Color(0xFF241A05),
  secondaryContainer: const Color(0xFF463311),
  onSecondaryContainer: const Color(0xFFFBEAC4),
  tertiary: const Color(0xFFE5484D),
  onTertiary: Colors.white,
  bg: const Color(0xFF0E0806),
  lowest: const Color(0xFF080403),
  low: const Color(0xFF120B07),
  surface: const Color(0xFF17100B),
  high: const Color(0xFF211710),
  highest: const Color(0xFF2C1F16),
  onSurface: const Color(0xFFF8EDE3),
  onSurfaceVariant: const Color(0xFFB7A08E),
  outline: const Color(0xFF5E4A3A),
  outlineVariant: const Color(0xFF33261E),
);

ColorScheme _arcticAuroraScheme() => _fx(
  primary: const Color(0xFF3ED3FF),
  onPrimary: const Color(0xFF02222E),
  primaryContainer: const Color(0xFF0B3D52),
  onPrimaryContainer: const Color(0xFFC4F1FF),
  secondary: const Color(0xFF5EEAD4),
  onSecondary: const Color(0xFF02211C),
  secondaryContainer: const Color(0xFF0E3A34),
  onSecondaryContainer: const Color(0xFFC6F7EC),
  tertiary: const Color(0xFFA5B4FC),
  onTertiary: const Color(0xFF141A3D),
  bg: const Color(0xFF050B12),
  lowest: const Color(0xFF020507),
  low: const Color(0xFF070E17),
  surface: const Color(0xFF0A141F),
  high: const Color(0xFF12222F),
  highest: const Color(0xFF1B2F42),
  onSurface: const Color(0xFFEAF7FF),
  onSurfaceVariant: const Color(0xFF93AEC2),
  outline: const Color(0xFF446073),
  outlineVariant: const Color(0xFF24394A),
);

ColorScheme _royalAmethystScheme() => _fx(
  primary: const Color(0xFFB983FF),
  onPrimary: const Color(0xFF22003D),
  primaryContainer: const Color(0xFF3D1E66),
  onPrimaryContainer: const Color(0xFFEBDEFF),
  secondary: const Color(0xFFE8B44A),
  onSecondary: const Color(0xFF241A05),
  secondaryContainer: const Color(0xFF463311),
  onSecondaryContainer: const Color(0xFFFBEAC4),
  tertiary: const Color(0xFFF472B6),
  onTertiary: const Color(0xFF3D0A26),
  bg: const Color(0xFF0B0512),
  lowest: const Color(0xFF050208),
  low: const Color(0xFF0F071A),
  surface: const Color(0xFF140A20),
  high: const Color(0xFF1E1130),
  highest: const Color(0xFF2A1842),
  onSurface: const Color(0xFFF5EDFF),
  onSurfaceVariant: const Color(0xFFB4A3C9),
  outline: const Color(0xFF5A4478),
  outlineVariant: const Color(0xFF31204A),
);

// ───────────────────────── PARTICLES ───────────────────────────

class _Particle {
  const _Particle(
    this.x,
    this.y,
    this.a,
    this.b,
    this.c,
  );

  final double x;
  final double y;
  final double a;
  final double b;
  final double c;
}

List<_Particle> _particles(int count, int seed) {
  final random = math.Random(seed);

  return List.generate(
    count,
    (_) => _Particle(
      random.nextDouble(),
      random.nextDouble(),
      random.nextDouble(),
      random.nextDouble(),
      random.nextDouble(),
    ),
  );
}

// ───────────────────────── BACKDROP ───────────────────────────

class ChristmasBackdrop extends StatefulWidget {
  const ChristmasBackdrop({
    super.key,
    required this.enabled,
    required this.child,
    this.theme = 'christmas',
  });

  final bool enabled;
  final String theme;
  final Widget child;

  static final ValueNotifier<bool> paused = ValueNotifier(false);

  @override
  State<ChristmasBackdrop> createState() =>
      _ChristmasBackdropState();
}

class _ChristmasBackdropState extends State<ChristmasBackdrop>
    with SingleTickerProviderStateMixin {
  final _time = ValueNotifier<double>(0);

  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();

    _ticker = createTicker((elapsed) {
      _time.value = elapsed.inMicroseconds / 1000000;
    });

    ChristmasBackdrop.paused.addListener(_sync);
    _sync();
  }

  @override
  void didUpdateWidget(ChristmasBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    final shouldRun =
        widget.enabled && !ChristmasBackdrop.paused.value;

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
    final top = MediaQuery.paddingOf(context).top;

    final bottom = MediaQuery.sizeOf(context).width < 700
        ? MediaQuery.paddingOf(context).bottom + 86
        : 0.0;

    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        widget.child,
        if (widget.enabled)
          Positioned.fill(
            child: IgnorePointer(
              child: ValueListenableBuilder<bool>(
                valueListenable: ChristmasBackdrop.paused,
                builder: (_, paused, _) {
                  if (paused) {
                    return const SizedBox.shrink();
                  }

                  return RepaintBoundary(
                    child: CustomPaint(
                      painter: _ChristmasPainter(
                        _time,
                        top,
                        bottom,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

// ───────────────────────── PAINTER ────────────────────────────

class _ChristmasPainter extends CustomPainter {
  _ChristmasPainter(
    this.time,
    this.topInset,
    this.bottom,
  ) : super(repaint: time);

  final ValueListenable<double> time;
  final double topInset;
  final double bottom;

  late final _stars = _particles(65, 100);
  late final _snowFar = _particles(65, 200);
  late final _snowMid = _particles(45, 300);
  late final _snowNear = _particles(25, 400);
  late final _sparkles = _particles(35, 500);
  late final _smoke = _particles(10, 600);

  final Paint _p = Paint();
  final Paint _glow = Paint()
    ..maskFilter = const MaskFilter.blur(
      BlurStyle.normal,
      9,
    );

  final Paint _soft = Paint()
    ..maskFilter = const MaskFilter.blur(
      BlurStyle.normal,
      3,
    );

  static const _red = Color(0xFFE53950);
  static const _gold = Color(0xFFFFD98A);
  static const _green = Color(0xFF21895C);
  static const _darkGreen = Color(0xFF0C382C);
  static const _snow = Color(0xFFEAF5FF);

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;

  // ───────────────────── HELPERS ─────────────────────

  void _circle(
    Canvas canvas,
    double x,
    double y,
    double radius,
    Color color,
  ) {
    _p
      ..color = color
      ..style = PaintingStyle.fill
      ..shader = null;

    canvas.drawCircle(
      Offset(x, y),
      radius,
      _p,
    );
  }

  void _star(
    Canvas canvas,
    double x,
    double y,
    double radius,
    Color color,
  ) {
    final path = Path();

    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4 - math.pi / 2;
      final r = i.isEven ? radius : radius * .28;

      final point = Offset(
        x + math.cos(angle) * r,
        y + math.sin(angle) * r,
      );

      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }

    path.close();

    _p
      ..color = color
      ..style = PaintingStyle.fill
      ..shader = null;

    canvas.drawPath(path, _p);
  }

  void _glowingCircle(
    Canvas canvas,
    Offset position,
    double radius,
    Color color,
  ) {
    _glow.color = color.withAlpha(90);
    canvas.drawCircle(
      position,
      radius * 3,
      _glow,
    );

    _circle(
      canvas,
      position.dx,
      position.dy,
      radius,
      color,
    );
  }

  void _pine(
    Canvas canvas,
    double x,
    double base,
    double height, {
    bool snow = true,
    bool decorated = false,
    double t = 0,
  }) {
    for (var layer = 0; layer < 4; layer++) {
      final top = base - height + layer * height * .22;
      final width = height * (.25 + layer * .11);

      final path = Path()
        ..moveTo(x, top)
        ..lineTo(x - width, top + height * .38)
        ..quadraticBezierTo(
          x,
          top + height * .32,
          x + width,
          top + height * .38,
        )
        ..close();

      _p.color = layer.isEven
          ? _darkGreen
          : const Color(0xFF14553B);

      canvas.drawPath(path, _p);

      if (snow) {
        final snowPath = Path()
          ..moveTo(x, top + height * .06)
          ..quadraticBezierTo(
            x - width * .3,
            top + height * .2,
            x - width * .55,
            top + height * .29,
          )
          ..quadraticBezierTo(
            x,
            top + height * .22,
            x + width * .55,
            top + height * .29,
          );

        _p
          ..color = const Color(0xFFDCEAF4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round;

        canvas.drawPath(snowPath, _p);
        _p.style = PaintingStyle.fill;
      }

      if (decorated && layer > 0) {
        final colors = [_red, _gold, const Color(0xFF66C8FF)];

        for (var i = 0; i < 3; i++) {
          final px = x + (i - 1) * width * .45;
          final py = top + height * .23;

          final pulse = .65 +
              .35 * math.sin(t * 2.5 + i + layer);

          _glowingCircle(
            canvas,
            Offset(px, py),
            2.1,
            colors[(i + layer) % colors.length]
                .withValues(alpha: pulse),
          );
        }
      }
    }

    _p.color = const Color(0xFF68462F);

    canvas.drawRect(
      Rect.fromLTWH(
        x - height * .035,
        base - 1,
        height * .07,
        height * .12,
      ),
      _p,
    );
  }

  // ───────────────────── SKY ─────────────────────

  void _sky(Canvas canvas, Size size, double t) {
    final rect = Offset.zero & size;

    _p.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0xFF030916),
        Color(0xFF0B1E35),
        Color(0xFF18334B),
        Color(0xFF253D4D),
      ],
    ).createShader(rect);

    canvas.drawRect(rect, _p);
    _p.shader = null;

    // Distant moonlight.

    final moon = Offset(
      size.width * .78,
      topInset + size.height * .16,
    );

    _glow.color = const Color(0x30DCEAFF);

    canvas.drawCircle(
      moon,
      58,
      _glow,
    );

    _circle(
      canvas,
      moon.dx,
      moon.dy,
      21,
      const Color(0xFFE7EDFF),
    );

    // Moon surface shadows.

    _circle(
      canvas,
      moon.dx + 6,
      moon.dy - 5,
      5,
      const Color(0xFFD1DBEF),
    );

    _circle(
      canvas,
      moon.dx - 6,
      moon.dy + 7,
      3,
      const Color(0xFFD1DBEF),
    );

    // Twinkling stars.

    for (final s in _stars) {
      final pulse = math.pow(
        math.sin(t * 1.2 + s.c * 6.28),
        2,
      ).toDouble();

      _star(
        canvas,
        s.x * size.width,
        topInset + 20 + s.y * size.height * .42,
        1.2 + s.a * 2.2,
        _gold.withValues(alpha: .2 + pulse * .75),
      );
    }

    // Distant mountain silhouettes.

    for (var i = 0; i < 4; i++) {
      final x = size.width * i / 3;

      final path = Path()
        ..moveTo(x - 130, size.height * .63)
        ..lineTo(x + 30, size.height * .36)
        ..lineTo(x + 90, size.height * .49)
        ..lineTo(x + 160, size.height * .34)
        ..lineTo(x + 300, size.height * .63)
        ..close();

      _p.color = const Color(0xFF182B40);
      canvas.drawPath(path, _p);

      final snowCap = Path()
        ..moveTo(x - 10, size.height * .43)
        ..lineTo(x + 30, size.height * .36)
        ..lineTo(x + 65, size.height * .43)
        ..lineTo(x + 30, size.height * .41)
        ..close();

      _p.color = const Color(0xFFDCE9F4);
      canvas.drawPath(snowCap, _p);
    }
  }

  // ───────────────────── VILLAGE HOUSES ─────────────────────

  void _house(
    Canvas canvas,
    double x,
    double y,
    double width,
    double height,
    double t,
    int variant,
  ) {
    final bodyColors = [
      const Color(0xFF49352D),
      const Color(0xFF35404B),
      const Color(0xFF594033),
      const Color(0xFF303E38),
    ];

    final body = bodyColors[variant % bodyColors.length];

    // House shadow.

    _p.color = const Color(0x66030A14);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(x, y + 5),
        width: width * 1.3,
        height: 14,
      ),
      _p,
    );

    // Main walls.

    _p.color = body;

    canvas.drawRect(
      Rect.fromLTWH(
        x - width / 2,
        y - height,
        width,
        height,
      ),
      _p,
    );

    // Roof.

    final roof = Path()
      ..moveTo(x - width * .62, y - height)
      ..lineTo(x, y - height - height * .42)
      ..lineTo(x + width * .62, y - height)
      ..close();

    _p.color = const Color(0xFF382B32);
    canvas.drawPath(roof, _p);

    // Snow on roof.

    final roofSnow = Path()
      ..moveTo(x - width * .68, y - height - 1)
      ..quadraticBezierTo(
        x - width * .3,
        y - height - height * .17,
        x,
        y - height - height * .42,
      )
      ..quadraticBezierTo(
        x + width * .3,
        y - height - height * .17,
        x + width * .68,
        y - height,
      )
      ..lineTo(x + width * .53, y - height + 5)
      ..lineTo(x - width * .55, y - height + 5)
      ..close();

    _p.color = const Color(0xFFE7F0F7);
    canvas.drawPath(roofSnow, _p);

    // Chimney.

    final chimneyX = x + width * .27;

    _p.color = const Color(0xFF513A36);

    canvas.drawRect(
      Rect.fromLTWH(
        chimneyX,
        y - height - height * .48,
        width * .12,
        height * .32,
      ),
      _p,
    );

    _p.color = const Color(0xFFE8F0F6);

    canvas.drawRect(
      Rect.fromLTWH(
        chimneyX - 2,
        y - height - height * .48,
        width * .15,
        4,
      ),
      _p,
    );

    // Warm windows.

    final windowWidth = width * .2;
    final windowY = y - height * .68;

    for (var i = -1; i <= 1; i += 2) {
      final wx = x + i * width * .25;

      _glowingCircle(
        canvas,
        Offset(wx, windowY + 8),
        12,
        const Color(0x44FFB84F),
      );

      _p.color = const Color(0xFFFFC66D);

      canvas.drawRect(
        Rect.fromLTWH(
          wx - windowWidth / 2,
          windowY,
          windowWidth,
          windowWidth * 1.2,
        ),
        _p,
      );

      _p.color = const Color(0xFF694B2D);

      canvas.drawLine(
        Offset(wx, windowY),
        Offset(wx, windowY + windowWidth * 1.2),
        _p..strokeWidth = 2,
      );

      canvas.drawLine(
        Offset(
          wx - windowWidth / 2,
          windowY + windowWidth * .6,
        ),
        Offset(
          wx + windowWidth / 2,
          windowY + windowWidth * .6,
        ),
        _p,
      );
    }

    // Front door.

    _p.color = const Color(0xFF271E1D);

    canvas.drawRect(
      Rect.fromLTWH(
        x - width * .1,
        y - height * .34,
        width * .2,
        height * .34,
      ),
      _p,
    );

    _circle(
      canvas,
      x + width * .06,
      y - height * .17,
      1.7,
      _gold,
    );

    // Christmas wreath.

    _p
      ..color = _green
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;

    canvas.drawCircle(
      Offset(x, y - height * .42),
      5,
      _p,
    );

    _p.style = PaintingStyle.fill;

    _circle(
      canvas,
      x,
      y - height * .42,
      2,
      _red,
    );

    // Smoke rising from chimney.

    for (final s in _smoke) {
      final progress =
          (s.y + t * (.025 + s.a * .015)) % 1;

      final smokeX = chimneyX +
          math.sin(t * .6 + s.b * 6.28 + progress * 3) *
              (5 + progress * 12);

      final smokeY =
          y - height - height * .48 - progress * 45;

      _soft.color = Colors.white.withValues(
        alpha: (1 - progress) * .16,
      );

      canvas.drawCircle(
        Offset(smokeX, smokeY),
        3 + progress * 8,
        _soft,
      );
    }

    // Small hanging roof lights.

    for (var i = 0; i < 5; i++) {
      final pulse = .5 +
          .5 * math.sin(t * 2 + i * 1.7 + variant);

      final color = i.isEven ? _red : _gold;

      _glowingCircle(
        canvas,
        Offset(
          x - width * .4 + i * width * .2,
          y - height - 2,
        ),
        2.2,
        color.withValues(alpha: pulse),
      );
    }
  }

  // ───────────────────── CHRISTMAS TREE ─────────────────────

  void _mainTree(Canvas canvas, double x, double ground, double t) {
    const height = 245.0;

    // Tree shadow.

    _p.color = const Color(0x55333D48);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(x, ground + 2),
        width: 145,
        height: 18,
      ),
      _p,
    );

    // Large layered tree.

    for (var i = 0; i < 6; i++) {
      final top = ground - height + i * 36.0;
      final width = 28.0 + i * 14;

      final path = Path()
        ..moveTo(x, top)
        ..lineTo(x - width, top + 72)
        ..quadraticBezierTo(
          x,
          top + 59,
          x + width,
          top + 72,
        )
        ..close();

      _p.color = i.isEven
          ? const Color(0xFF126044)
          : const Color(0xFF0B4936);

      canvas.drawPath(path, _p);

      // Snow on branches.

      final snowPath = Path()
        ..moveTo(x - width * .8, top + 55)
        ..quadraticBezierTo(
          x,
          top + 68,
          x + width * .8,
          top + 55,
        );

      _p
        ..color = const Color(0xFFDDEAF3)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round;

      canvas.drawPath(snowPath, _p);
      _p.style = PaintingStyle.fill;
    }

    // Tree trunk.

    _p.color = const Color(0xFF65442B);

    canvas.drawRect(
      Rect.fromLTWH(
        x - 8,
        ground - 5,
        16,
        25,
      ),
      _p,
    );

    // Spiral garland.

    final garland = Path();

    for (var i = 0; i <= 100; i++) {
      final u = i / 100;
      final y = ground - height + u * height * .88;

      final width = 14 + u * 105;

      final angle = u * math.pi * 7 + t * .13;

      final px = x + math.sin(angle) * width;

      if (i == 0) {
        garland.moveTo(px, y);
      } else {
        garland.lineTo(px, y);
      }
    }

    _p
      ..color = const Color(0xFFFFD98A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawPath(garland, _p);
    _p.style = PaintingStyle.fill;

    // Ornaments.

    final ornamentColors = [
      _red,
      _gold,
      const Color(0xFF66B9FF),
      const Color(0xFFE8D6FF),
      const Color(0xFF64C991),
    ];

    for (var i = 0; i < 34; i++) {
      final progress = (i + .5) / 34;
      final y = ground - height + progress * height * .86;

      final width = 18 + progress * 100;

      final angle = progress * math.pi * 7 + t * .13;

      final px = x + math.sin(angle) * width;

      final color = ornamentColors[i % ornamentColors.length];

      _glowingCircle(
        canvas,
        Offset(px, y),
        i % 4 == 0 ? 4.1 : 3,
        color.withValues(
          alpha: .65 +
              .35 * math.sin(t * 2 + i),
        ),
      );
    }

    // Tree topper glow.

    _glow.color = _gold.withValues(alpha: .4);

    canvas.drawCircle(
      Offset(x, ground - height - 12),
      30,
      _glow,
    );

    _star(
      canvas,
      x,
      ground - height - 12,
      15,
      _gold,
    );

    // Topper rays.

    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4 + t * .15;

      final start = Offset(
        x + math.cos(angle) * 20,
        ground - height - 12 + math.sin(angle) * 20,
      );

      final end = Offset(
        x + math.cos(angle) * 30,
        ground - height - 12 + math.sin(angle) * 30,
      );

      _p
        ..color = _gold.withValues(alpha: .6)
        ..strokeWidth = 1;

      canvas.drawLine(start, end, _p);
    }

    // Gifts under the tree.

    for (var i = 0; i < 7; i++) {
      final gx = x - 52 + (i % 4) * 28;
      final gy = ground - 15 - (i ~/ 4) * 5;
      final gw = 21.0 + (i % 3) * 4;

      _p.color = [
        _red,
        const Color(0xFF176B48),
        const Color(0xFFD7A84E),
      ][i % 3];

      canvas.drawRect(
        Rect.fromLTWH(gx, gy - 18, gw, 18),
        _p,
      );

      _p.color = _gold;

      canvas.drawRect(
        Rect.fromLTWH(
          gx + gw * .43,
          gy - 18,
          3,
          18,
        ),
        _p,
      );

      _star(
        canvas,
        gx + gw / 2,
        gy - 20,
        4,
        _gold,
      );
    }
  }

  // ───────────────────── FIREPLACE ─────────────────────

  void _fireplace(
    Canvas canvas,
    double x,
    double ground,
    double t,
  ) {
    final width = 108.0;
    final height = 88.0;

    // Warm fireplace lighting.

    _glow.color = const Color(0x66FF7A24);

    canvas.drawCircle(
      Offset(x, ground - 38),
      65,
      _glow,
    );

    // Fireplace stone structure.

    _p.color = const Color(0xFF54423A);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x - width / 2,
          ground - height,
          width,
          height,
        ),
        const Radius.circular(5),
      ),
      _p,
    );

    // Decorative brick lines.

    _p
      ..color = const Color(0xFF8A7061)
      ..strokeWidth = 2;

    for (var i = 0; i < 4; i++) {
      final y = ground - height + 20 + i * 18;

      canvas.drawLine(
        Offset(x - width / 2 + 4, y),
        Offset(x + width / 2 - 4, y),
        _p,
      );
    }

    // Fire opening.

    _p.color = const Color(0xFF160D0B);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x - 35,
          ground - 59,
          70,
          49,
        ),
        const Radius.circular(20),
      ),
      _p,
    );

    // Fire glow.

    final flicker = .8 + .2 * math.sin(t * 8);

    _glow.color = const Color(0xFFFF6A16)
        .withValues(alpha: flicker * .8);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(x, ground - 32),
        width: 50,
        height: 38,
      ),
      _glow,
    );

    // Animated flames.

    for (var i = 0; i < 5; i++) {
      final fx = x - 22 + i * 11.0;

      final flameHeight = 19 +
          15 * math.pow(
            math.sin(t * 6 + i * 1.8).abs(),
            1.2,
          ).toDouble();

      final flame = Path()
        ..moveTo(fx - 7, ground - 12)
        ..quadraticBezierTo(
          fx - 9,
          ground - flameHeight * .6,
          fx + math.sin(t * 5 + i) * 3,
          ground - flameHeight,
        )
        ..quadraticBezierTo(
          fx + 9,
          ground - flameHeight * .5,
          fx + 7,
          ground - 12,
        )
        ..close();

      _p.color = i.isEven
          ? const Color(0xFFFF8C20)
          : const Color(0xFFFFD15B);

      canvas.drawPath(flame, _p);
    }

    // Fireplace mantel.

    _p.color = const Color(0xFF6A3E29);

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          x - 62,
          ground - height - 8,
          124,
          12,
        ),
        const Radius.circular(3),
      ),
      _p,
    );

    // Pine garland on mantel.

    final garland = Path()
      ..moveTo(x - 57, ground - height - 9)
      ..quadraticBezierTo(
        x,
        ground - height + 22,
        x + 57,
        ground - height - 9,
      );

    _p
      ..color = _green
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6;

    canvas.drawPath(garland, _p);
    _p.style = PaintingStyle.fill;

    // Stockings.

    for (var i = 0; i < 3; i++) {
      final sx = x - 34 + i * 34;

      final color = i.isEven ? _red : _green;

      _p.color = color;

      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            sx - 7,
            ground - height + 5,
            14,
            24,
          ),
          const Radius.circular(4),
        ),
        _p,
      );

      _p.color = const Color(0xFFFFF0DA);

      canvas.drawRect(
        Rect.fromLTWH(
          sx - 8,
          ground - height + 4,
          16,
          5,
        ),
        _p,
      );

      _circle(
        canvas,
        sx,
        ground - height + 16,
        2,
        _gold,
      );
    }

    // Floating embers.

    for (var i = 0; i < 12; i++) {
      final progress = (i * .11 + t * .09) % 1;

      final ex = x +
          math.sin(t * 2 + i * 3) * 24;

      final ey = ground - 25 - progress * 100;

      _glowingCircle(
        canvas,
        Offset(ex, ey),
        1.2,
        _gold.withValues(alpha: 1 - progress),
      );
    }
  }

  // ───────────────────── SNOWMAN ─────────────────────

  void _snowman(Canvas canvas, double x, double ground, double t) {
    _circle(
      canvas,
      x,
      ground - 15,
      19,
      const Color(0xFFE8F1FA),
    );

    _circle(
      canvas,
      x,
      ground - 43,
      14,
      Colors.white,
    );

    // Hat.

    _p.color = const Color(0xFF252D39);

    canvas.drawRect(
      Rect.fromLTWH(x - 14, ground - 61, 28, 5),
      _p,
    );

    canvas.drawRect(
      Rect.fromLTWH(x - 9, ground - 78, 18, 19),
      _p,
    );

    // Eyes.

    _circle(canvas, x - 5, ground - 47, 1.8, Colors.black);
    _circle(canvas, x + 5, ground - 47, 1.8, Colors.black);

    // Carrot nose.

    _p.color = const Color(0xFFFF9436);

    canvas.drawPath(
      Path()
        ..moveTo(x, ground - 42)
        ..lineTo(x + 13, ground - 39)
        ..lineTo(x, ground - 36)
        ..close(),
      _p,
    );

    // Smile.

    _p
      ..color = const Color(0xFF45342D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3;

    canvas.drawArc(
      Rect.fromLTWH(x - 6, ground - 42, 12, 9),
      .2,
      2.5,
      false,
      _p,
    );

    _p.style = PaintingStyle.fill;

    // Scarf.

    _p.color = _red;

    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x - 13, ground - 33, 26, 7),
        const Radius.circular(3),
      ),
      _p,
    );

    canvas.drawRect(
      Rect.fromLTWH(x + 5, ground - 30, 6, 18),
      _p,
    );

    // Buttons.

    for (var i = 0; i < 3; i++) {
      _circle(
        canvas,
        x,
        ground - 22 + i * 9,
        1.7,
        const Color(0xFF313943),
      );
    }

    // Arms.

    _p
      ..color = const Color(0xFF68472D)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;

    canvas.drawLine(
      Offset(x - 12, ground - 26),
      Offset(x - 34, ground - 38),
      _p,
    );

    canvas.drawLine(
      Offset(x + 12, ground - 26),
      Offset(x + 34, ground - 38),
      _p,
    );

    // Magical glow.

    final pulse = .5 + .5 * math.sin(t * 2);

    _glowingCircle(
      canvas,
      Offset(x - 34, ground - 38),
      2,
      _gold.withValues(alpha: pulse),
    );
  }

  // ───────────────────── LANTERNS ─────────────────────

  void _lantern(Canvas canvas, double x, double y, double t) {
    _p
      ..color = const Color(0xFF40352D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawRect(
      Rect.fromLTWH(x - 7, y - 10, 14, 19),
      _p,
    );

    canvas.drawArc(
      Rect.fromLTWH(x - 5, y - 17, 10, 12),
      math.pi,
      math.pi,
      false,
      _p,
    );

    _p.style = PaintingStyle.fill;

    final pulse = .7 + .3 * math.sin(t * 2.4 + x);

    _glowingCircle(
      canvas,
      Offset(x, y),
      4,
      _gold.withValues(alpha: pulse),
    );
  }

  // ───────────────────── SNOW ─────────────────────

  void _snowfall(Canvas canvas, Size size, double t) {
    final layers = [
      (_snowFar, .035, 1.0, .28),
      (_snowMid, .075, 2.0, .55),
      (_snowNear, .13, 3.4, .9),
    ];

    for (final layer in layers) {
      final particles = layer.$1;
      final speed = layer.$2;
      final baseSize = layer.$3;
      final opacity = layer.$4;

      for (final flake in particles) {
        final progress =
            (flake.y + t * speed * (.7 + flake.a * .5)) % 1;

        final x = (
          flake.x +
          math.sin(
            t * (.35 + flake.b) + flake.c * 6.28,
          ) * .025
        ) * size.width;

        final y = progress * size.height;

        final radius = baseSize * (.7 + flake.c * .6);

        _p.color = Colors.white.withValues(
          alpha: opacity,
        );

        canvas.drawCircle(
          Offset(x, y),
          radius,
          _p,
        );

        // Occasional sparkling snowflakes.

        if (flake.c > .85) {
          _p.color = Colors.white.withValues(
            alpha: opacity * .5,
          );

          canvas.drawLine(
            Offset(x - radius * 2, y),
            Offset(x + radius * 2, y),
            _p..strokeWidth = .8,
          );

          canvas.drawLine(
            Offset(x, y - radius * 2),
            Offset(x, y + radius * 2),
            _p,
          );
        }
      }
    }
  }

  // ───────────────────── SANTA'S SLEIGH ─────────────────────

  void _santa(Canvas canvas, Size size, double t) {
    // Appears occasionally rather than constantly.

    final cycle = t % 75;

    if (cycle < 9 || cycle > 25) return;

    final progress = (cycle - 9) / 16;

    final x = -150 + progress * (size.width + 300);

    final y = topInset +
        size.height * .19 +
        math.sin(progress * math.pi * 3) * 12;

    canvas.save();
    canvas.translate(x, y);

    // Magical golden trail.

    for (var i = 0; i < 18; i++) {
      final alpha = (1 - i / 18) * .7;

      _glowingCircle(
        canvas,
        Offset(
          -i * 8.0,
          math.sin(t * 4 + i) * 4,
        ),
        1.6,
        _gold.withValues(alpha: alpha),
      );
    }

    // Reindeer.

    for (var i = 0; i < 3; i++) {
      final rx = 65.0 + i * 27;
      final bounce = math.sin(t * 8 + i) * 3;

      _p.color = const Color(0xFF805331);

      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(rx, bounce),
          width: 22,
          height: 12,
        ),
        _p,
      );

      _circle(
        canvas,
        rx + 12,
        -5 + bounce,
        5,
        const Color(0xFF805331),
      );

      _p
        ..color = _gold
        ..strokeWidth = 1.5
        ..style = PaintingStyle.stroke;

      canvas.drawLine(
        Offset(rx + 12, -9 + bounce),
        Offset(rx + 8, -19 + bounce),
        _p,
      );

      canvas.drawLine(
        Offset(rx + 12, -9 + bounce),
        Offset(rx + 18, -19 + bounce),
        _p,
      );

      _p.style = PaintingStyle.fill;

      if (i == 0) {
        _circle(
          canvas,
          rx + 15,
          -5 + bounce,
          2,
          _red,
        );
      }
    }

    // Sleigh.

    _p.color = _red;

    final sleigh = Path()
      ..moveTo(-35, -5)
      ..quadraticBezierTo(-20, 5, 20, 3)
      ..quadraticBezierTo(40, 0, 39, -13)
      ..quadraticBezierTo(43, 16, 15, 18)
      ..lineTo(-27, 13)
      ..close();

    canvas.drawPath(sleigh, _p);

    _p
      ..color = _gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;

    canvas.drawArc(
      Rect.fromLTWH(-40, 5, 85, 25),
      .1,
      math.pi * .9,
      false,
      _p,
    );

    _p.style = PaintingStyle.fill;

    // Santa.

    _circle(
      canvas,
      0,
      -10,
      10,
      _red,
    );

    _circle(
      canvas,
      2,
      -24,
      5,
      const Color(0xFFFFD9B7),
    );

    _p.color = Colors.white;

    canvas.drawCircle(
      const Offset(2, -20),
      5,
      _p,
    );

    _p.color = Colors.white;

    canvas.drawCircle(
      const Offset(-2, -29),
      3,
      _p,
    );

    _p.color = _red;

    canvas.drawPath(
      Path()
        ..moveTo(-4, -29)
        ..lineTo(9, -29)
        ..lineTo(1, -42)
        ..close(),
      _p,
    );

    canvas.restore();
  }

  // ───────────────────── AURORA ─────────────────────

  void _aurora(Canvas canvas, Size size, double t) {
    for (var band = 0; band < 2; band++) {
      final path = Path();

      for (var x = 0.0; x <= size.width + 10; x += 16) {
        final y = topInset +
            65 +
            band * 24 +
            math.sin(
              x * .009 + t * .25 + band,
            ) * 22 +
            math.sin(
              x * .018 - t * .16,
            ) * 12;

        if (x == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }

      path.lineTo(size.width, topInset + 200);
      path.lineTo(0, topInset + 200);
      path.close();

      _p.shader = ui.Gradient.linear(
        Offset(0, topInset + 50),
        Offset(0, topInset + 200),
        [
          const Color(0x5535DFA0),
          const Color(0x001EAC9B),
        ],
      );

      canvas.drawPath(path, _p);
      _p.shader = null;
    }
  }

  // ───────────────────── GROUND & FOG ─────────────────────

  void _ground(Canvas canvas, Size size, double ground, double t) {
    _p.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        Color(0x00DDEEFF),
        Color(0x33DCEAF5),
        Color(0x77EAF5FF),
      ],
    ).createShader(
      Rect.fromLTWH(
        0,
        ground - 60,
        size.width,
        100,
      ),
    );

    canvas.drawRect(
      Rect.fromLTWH(
        0,
        ground - 60,
        size.width,
        size.height - ground + 60,
      ),
      _p,
    );

    _p.shader = null;

    // Soft drifting ground mist.

    for (var i = 0; i < 4; i++) {
      final x = size.width * (.15 + i * .24) +
          math.sin(t * .09 + i) * 28;

      _soft.color = Colors.white.withValues(alpha: .09);

      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, ground - 8 - i * 10),
          width: 100,
          height: 19,
        ),
        _soft,
      );
    }

    // Snowbanks.

    _p.color = const Color(0xFFE5EFF8);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(size.width * .5, ground + 30),
        width: size.width * 1.5,
        height: 100,
      ),
      _p,
    );
  }

  // ───────────────────── MAIN PAINT ─────────────────────

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;

    final t = time.value;
    final w = size.width;
    final h = size.height;
    final ground = h - bottom;

    // 1. Midnight winter sky.

    _sky(canvas, size, t);

    // 2. Distant northern lights.

    _aurora(canvas, size, t);

    // 3. Background forest.

    for (var i = 0; i < 17; i++) {
      final x = i * w / 16;

      _pine(
        canvas,
        x,
        ground - 25,
        75 + (i % 4) * 17,
      );
    }

    // 4. Snowy village houses.

    _house(canvas, w * .10, ground - 5, 83, 73, t, 0);
    _house(canvas, w * .28, ground + 2, 105, 95, t, 1);
    _house(canvas, w * .70, ground + 2, 100, 88, t, 2);
    _house(canvas, w * .91, ground - 5, 86, 75, t, 3);

    // 5. Additional snowy trees.

    for (var i = 0; i < 9; i++) {
      final x = w * (i + .5) / 9;

      if ((x - w * .5).abs() < 95) continue;

      _pine(
        canvas,
        x,
        ground + 3,
        65 + (i % 3) * 15,
      );
    }

    // 6. Ground.

    _ground(canvas, size, ground, t);

    // 7. Christmas lanterns.

    _lantern(canvas, w * .06, ground - 95, t);
    _lantern(canvas, w * .38, ground - 58, t);
    _lantern(canvas, w * .62, ground - 58, t);
    _lantern(canvas, w * .94, ground - 95, t);

    // 8. Central Christmas tree.

    _mainTree(canvas, w * .5, ground, t);

    // 9. Decorative trees.

    _pine(
      canvas,
      w * .20,
      ground + 2,
      115,
      decorated: true,
      t: t,
    );

    _pine(
      canvas,
      w * .80,
      ground + 2,
      115,
      decorated: true,
      t: t,
    );

    // 10. Fireplace.

    _fireplace(
      canvas,
      w * .12,
      ground + 3,
      t,
    );

    // 11. Snowman.

    _snowman(
      canvas,
      w * .89,
      ground + 5,
      t,
    );

    // 12. Additional magical sparkles.

    for (final s in _sparkles) {
      final pulse = math.pow(
        math.sin(t * 1.5 + s.a * 6.28),
        2,
      ).toDouble();

      final x = s.x * w;
      final y = ground -
          ((s.y + t * .018) % 1) * ground;

      if (pulse > .65) {
        _star(
          canvas,
          x,
          y,
          2 + s.b * 3,
          _gold.withValues(alpha: pulse * .75),
        );
      }
    }

    // 13. Santa and reindeer.

    _santa(canvas, size, t);

    // 14. Snowfall in three depths.

    _snowfall(canvas, size, t);
  }
}
