import 'package:bluetooth_attendance_tracker/core/theme/app_theme.dart';
import 'package:bluetooth_attendance_tracker/core/widgets/ui.dart';
import 'package:bluetooth_attendance_tracker/features/common/status_screen.dart';
import 'package:bluetooth_attendance_tracker/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Renders real screens on a small phone, at 200 % text size, in RTL and
/// non-Latin languages. Any overflow fails the test.
Widget harness(Widget child, {required Locale locale, double textScale = 2.0, bool dark = false}) {
  return ProviderScope(
    child: MaterialApp(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: child,
    ),
  );
}

class _SamplePage extends StatelessWidget {
  const _SamplePage();

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return LargeTitlePage(
      title: l10n.classes,
      actions: [IconButton(tooltip: l10n.addClass, icon: const Icon(Icons.add), onPressed: () {})],
      children: [
        StatusCard(
          icon: Icons.bluetooth_disabled,
          tone: Tone.warning,
          title: l10n.needsBluetooth,
          message: l10n.notActivatedBody,
          actionLabel: l10n.turnOn,
          onAction: () {},
        ),
        Section(
          header: l10n.recent,
          footer: l10n.privacyNote,
          children: [
            AppTile(
              leading: const IconBadge(Icons.check),
              title: l10n.unrecognizedPhones(3),
              subtitle: l10n.waitingForStudentsHint,
              trailing: Text(l10n.synced),
              showChevron: true,
              onTap: () {},
            ),
            AppTile(title: l10n.autoCheckIn, trailing: Switch.adaptive(value: true, onChanged: (_) {})),
          ],
        ),
        SegmentedPicker<int>(
          value: 1,
          options: {0: l10n.rangeNear, 1: l10n.rangeRoom, 2: l10n.rangeHall},
          onChanged: (_) {},
        ),
        const SizedBox(height: 16),
        PrimaryButton(label: l10n.createAccount, onPressed: () {}),
      ],
    );
  }
}

void main() {
  Future<void> pumpSmallPhone(WidgetTester tester, Widget widget) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(widget);
    await tester.pumpAndSettle();
  }

  for (final code in ['en', 'es', 'hi', 'ar']) {
    testWidgets('sample page lays out at 200% text in $code', (tester) async {
      await pumpSmallPhone(tester, harness(const _SamplePage(), locale: Locale(code)));
      expect(tester.takeException(), isNull);
      // Scroll through the whole page; every part must lay out cleanly.
      await tester.scrollUntilVisible(
        find.byType(PrimaryButton),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(PrimaryButton), findsOneWidget);
    });

    testWidgets('status screen lays out at 200% text in $code (dark)', (tester) async {
      await pumpSmallPhone(
        tester,
        harness(const StatusScreen.pendingApproval(institutionCode: 'GREENFIELD_HIGH'), locale: Locale(code), dark: true),
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('Arabic renders right-to-left', (tester) async {
    await pumpSmallPhone(tester, harness(const _SamplePage(), locale: const Locale('ar'), textScale: 1));
    final context = tester.element(find.byType(Section));
    expect(Directionality.of(context), TextDirection.rtl);
  });

  testWidgets('icon-only buttons expose a label to screen readers', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpSmallPhone(tester, harness(const _SamplePage(), locale: const Locale('en'), textScale: 1));
    expect(tester.getSemantics(find.byTooltip('Add class')), containsSemantics(tooltip: 'Add class', isButton: true));
    handle.dispose();
  });

  test('accent text colours meet WCAG AA on their backgrounds', () {
    double luminance(Color c) => c.computeLuminance();
    double contrast(Color a, Color b) {
      final la = luminance(a);
      final lb = luminance(b);
      final hi = la > lb ? la : lb;
      final lo = la > lb ? lb : la;
      return (hi + 0.05) / (lo + 0.05);
    }

    for (final colors in [AppColors.light, AppColors.dark]) {
      for (final fg in [colors.accent, colors.secondaryLabel, colors.success, colors.danger]) {
        expect(contrast(fg, colors.cell), greaterThanOrEqualTo(4.5), reason: '$fg on ${colors.cell}');
      }
    }
    // Primary buttons: white on the button fill.
    expect(contrast(Colors.white, AppColors.light.accent), greaterThanOrEqualTo(4.5));
    expect(contrast(Colors.white, const Color(0xFF0062CC)), greaterThanOrEqualTo(4.5));
  });
}
