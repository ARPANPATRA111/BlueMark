import 'dart:io';
import 'dart:math' as math;

import 'package:bluetooth_attendance_tracker/core/widgets/brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The mark exists as a Flutter painter and as Android vector drawables;
/// these tests keep them identical (Docs/brand.md).
void main() {
  String fmt(double v) {
    final s = v.toStringAsFixed(2);
    return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
  }

  String arcPath(double r) {
    final c = BrandMarkPainter.arcCenter;
    final a0 = BrandMarkPainter.arcStart, a1 = BrandMarkPainter.arcStart + BrandMarkPainter.arcSweep;
    final x0 = c.dx + r * math.cos(a0), y0 = c.dy + r * math.sin(a0);
    final x1 = c.dx + r * math.cos(a1), y1 = c.dy + r * math.sin(a1);
    return 'M${fmt(x0)},${fmt(y0)} A${fmt(r)},${fmt(r)} 0 0,1 ${fmt(x1)},${fmt(y1)}';
  }

  final checkPath = 'M${BrandMarkPainter.check.map((p) => '${fmt(p.dx)},${fmt(p.dy)}').join(' L')}';

  for (final file in [
    'ic_launcher_foreground.xml',
    'ic_launcher_monochrome.xml',
    'splash_mark.xml',
    'ic_stat_bluemark.xml',
  ]) {
    test('$file matches the Flutter painter', () {
      final xml = File('android/app/src/main/res/drawable/$file').readAsStringSync();
      for (final r in BrandMarkPainter.arcRadii) {
        expect(xml, contains('android:pathData="${arcPath(r)}"'));
      }
      expect(xml, contains('android:pathData="$checkPath"'));
      expect(xml, contains('android:strokeWidth="${fmt(BrandMarkPainter.arcWidth)}"'));
      expect(xml, contains('android:strokeWidth="${fmt(BrandMarkPainter.checkWidth)}"'));
      expect(xml, contains('android:viewportWidth="108"'));
    });
  }

  test('adaptive icon declares background, foreground and themed monochrome layers', () {
    final xml = File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml').readAsStringSync();
    expect(xml, contains('@drawable/ic_launcher_background'));
    expect(xml, contains('@drawable/ic_launcher_foreground'));
    expect(xml, contains('<monochrome'));
  });

  test('native splash colours match BrandColors', () {
    String hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
    final light = File('android/app/src/main/res/values/colors.xml').readAsStringSync();
    final dark = File('android/app/src/main/res/values-night/colors.xml').readAsStringSync();
    expect(light, contains(hex(BrandColors.splashLight)));
    expect(dark, contains(hex(BrandColors.splashDark)));
    expect(light, contains(hex(BrandColors.badge)));
  });

  testWidgets('BrandSplash matches the native splash in both themes', (tester) async {
    for (final brightness in Brightness.values) {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpWidget(const MaterialApp(home: BrandSplash()));
      final box = tester.widget<ColoredBox>(find.descendant(of: find.byType(BrandSplash), matching: find.byType(ColoredBox)).first);
      expect(box.color, brightness == Brightness.dark ? BrandColors.splashDark : BrandColors.splashLight);
      final mark = tester.widget<BrandMark>(find.byType(BrandMark));
      expect(mark.size, brightness == Brightness.dark ? 240 : 288, reason: 'Android 12 splash icon sizes');
    }
    tester.platformDispatcher.clearPlatformBrightnessTestValue();
  });
}
