import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Brand colours shared with the native splash screens
/// (android/app/src/main/res/values*/colors.xml, iOS LaunchBackground).
class BrandColors {
  const BrandColors._();

  static const Color splashLight = Color(0xFF0B6BE6);
  static const Color splashDark = Color(0xFF000000);
  static const Color badge = Color(0xFF1670E8);
  static const Color gradientTop = Color(0xFF2F8CFF);
  static const Color gradientBottom = Color(0xFF0052C2);
}

/// The BlueMark mark: two broadcast arcs over a check ("marked present over
/// Bluetooth"). Geometry is in a 108-unit canvas — identical to the Android
/// vector drawables and the generated iOS images, so every rendering matches.
class BrandMarkPainter extends CustomPainter {
  const BrandMarkPainter({this.color = Colors.white});

  final Color color;

  static const Offset arcCenter = Offset(54, 52);
  static const List<double> arcRadii = <double>[12.5, 22];
  static const double arcStart = -140 * math.pi / 180;
  static const double arcSweep = 100 * math.pi / 180;
  static const double arcWidth = 6.2;
  static const List<Offset> check = <Offset>[Offset(39.5, 66.5), Offset(50, 77), Offset(69.5, 57.5)];
  static const double checkWidth = 8.8;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = math.min(size.width, size.height) / 108;
    canvas.save();
    canvas.translate((size.width - 108 * unit) / 2, (size.height - 108 * unit) / 2);
    canvas.scale(unit);

    final arcPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = arcWidth
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    for (final r in arcRadii) {
      canvas.drawArc(Rect.fromCircle(center: arcCenter, radius: r), arcStart, arcSweep, false, arcPaint);
    }

    final checkPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = checkWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    canvas.drawPath(
      Path()
        ..moveTo(check[0].dx, check[0].dy)
        ..lineTo(check[1].dx, check[1].dy)
        ..lineTo(check[2].dx, check[2].dy),
      checkPaint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(BrandMarkPainter oldDelegate) => oldDelegate.color != color;
}

/// The mark on a transparent background. [size] is the 108-unit canvas size.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, required this.size, this.color = Colors.white});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(size: Size.square(size), painter: BrandMarkPainter(color: color)),
    );
  }
}

/// App-icon style badge (gradient squircle + mark), used in headers.
class BrandBadge extends StatelessWidget {
  const BrandBadge({super.key, this.size = 76});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.2237),
          gradient: const LinearGradient(
            colors: [BrandColors.gradientTop, BrandColors.gradientBottom],
            begin: Alignment(-0.6, -1),
            end: Alignment(0.6, 1),
          ),
        ),
        child: BrandMark(size: size),
      ),
    );
  }
}

/// Flutter twin of the native launch screen, shown while the app starts so the
/// hand-off from the OS splash is invisible. Sizes match the Android 12+
/// SplashScreen spec (288 dp icon; 240 dp + 160 dp badge in dark mode).
class BrandSplash extends StatelessWidget {
  const BrandSplash({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = MediaQuery.platformBrightnessOf(context) == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: dark ? BrandColors.splashDark : BrandColors.splashLight,
      ),
      child: Semantics(
        label: 'BlueMark',
        child: ColoredBox(
          color: dark ? BrandColors.splashDark : BrandColors.splashLight,
          child: Center(
            child: dark
                ? Stack(
                    alignment: Alignment.center,
                    children: [
                      Container(
                        width: 160,
                        height: 160,
                        decoration: const BoxDecoration(color: BrandColors.badge, shape: BoxShape.circle),
                      ),
                      const BrandMark(size: 240),
                    ],
                  )
                : const BrandMark(size: 288),
          ),
        ),
      ),
    );
  }
}
