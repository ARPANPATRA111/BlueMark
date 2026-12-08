// Walks every screen, sheet and dialog of the real app at 200 % system text
// on a small phone (320 × 640) in all four languages. Any layout overflow or
// exception anywhere fails the test.
import 'dart:typed_data';

import 'package:bluetooth_attendance_tracker/features/auth/presentation/auth_screen.dart';
import 'package:bluetooth_attendance_tracker/l10n/app_localizations.dart';
import 'package:bluetooth_attendance_tracker/main.dart';
import 'package:bluetooth_attendance_tracker/models/app_runtime_settings.dart';
import 'package:bluetooth_attendance_tracker/models/app_user_role.dart';
import 'package:bluetooth_attendance_tracker/models/attendance_record.dart';
import 'package:bluetooth_attendance_tracker/models/class_room.dart';
import 'package:bluetooth_attendance_tracker/models/student_profile.dart';
import 'package:bluetooth_attendance_tracker/core/theme/app_theme.dart';
import 'package:bluetooth_attendance_tracker/services/ble_protocol.dart';
import 'package:bluetooth_attendance_tracker/services/hive_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_ble_bridge.dart';

const _locales = ['en', 'es', 'hi', 'ar'];

void main() {
  final hive = HiveService.instance;

  setUpAll(() async {
    await openTestHive();
    await hive.replaceRoster({
      'A001': 'Alexandra Konstantinopoulou-Smith',
      'B002': 'Bob Lee',
      'C003': 'Cara Diaz',
    });
    await hive.saveClassRooms(const [
      ClassRoom(id: 'c1', subject: 'Advanced Computational Thermodynamics', section: 'Section B-2'),
      ClassRoom(id: 'c2', subject: 'Maths', section: ''),
    ]);
    await hive.saveAttendanceRecord(AttendanceRecord(
      id: 'r1',
      sessionId: 'r1',
      classId: 'c2',
      classLabel: 'Maths',
      createdAt: DateTime.now().subtract(const Duration(days: 1)),
      teacherId: 't',
      students: [
        AttendanceStudent(rollNumber: 'A001', name: 'Alexandra Konstantinopoulou-Smith', rssi: -60, detectedAt: DateTime.now()),
        AttendanceStudent(rollNumber: 'B002', name: 'Bob Lee', rssi: 0, detectedAt: DateTime.now(), source: 'manual'),
      ],
      synced: false,
    ));
    await hive.saveSettings(const AppRuntimeSettings(duplicateWindowMinutes: 0));
    await hive.saveStudentProfile(StudentProfile(rollNumber: 'A001', name: 'Alexandra Konstantinopoulou-Smith', createdAt: DateTime.now()));
  });

  void configure(WidgetTester tester, String code) {
    tester.view.physicalSize = const Size(960, 1920);
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2.0;
    tester.platformDispatcher.localesTestValue = [Locale(code)];
    addTearDown(() {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      tester.platformDispatcher.clearLocalesTestValue();
    });
  }

  /// Scrolls every visible scrollable to its end, checking for layout errors.
  Future<void> sweep(WidgetTester tester, String where) async {
    expect(tester.takeException(), isNull, reason: '$where (initial)');
    final scrollables = find.byType(Scrollable).hitTestable();
    for (var i = 0; i < scrollables.evaluate().length && i < 3; i++) {
      final s = scrollables.at(i);
      for (var step = 0; step < 12; step++) {
        final state = tester.state<ScrollableState>(s);
        if (state.position.pixels >= state.position.maxScrollExtent) {
          break;
        }
        await tester.drag(s, const Offset(0, -500), warnIfMissed: false);
        await pumpFor(tester, const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: '$where (scrolled)');
      }
    }
  }

  /// Brings [target] on screen, scrolling whichever way finds it (lazy lists
  /// drop children that scrolled away).
  Future<void> reveal(WidgetTester tester, Finder target) async {
    if (target.evaluate().isEmpty) {
      final scrollable = find.byType(Scrollable).hitTestable().first;
      try {
        await tester.scrollUntilVisible(target, 250, scrollable: scrollable, maxScrolls: 20);
      } on StateError {
        await tester.scrollUntilVisible(target, -250, scrollable: scrollable, maxScrolls: 40);
      }
    }
    await tester.ensureVisible(target.last);
    await pumpFor(tester, const Duration(milliseconds: 300));
  }

  /// Closes the top sheet/dialog the way Android's Back gesture does.
  Future<void> dismissTop(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await pumpFor(tester, const Duration(milliseconds: 500));
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await reveal(tester, find.text(text));
    await tester.tap(find.text(text).last, warnIfMissed: false);
    await pumpFor(tester, const Duration(milliseconds: 600));
  }

  for (final code in _locales) {
    final l10n = AppLocalizations(Locale(code));

    testWidgets('[$code] teacher: every tab, live session, sheets and dialogs', (tester) async {
      configure(tester, code);
      final ble = FakeBleBridge();
      await hive.saveRole(AppUserRole.teacher);
      await tester.pumpWidget(const ProviderScope(child: BlueMarkApp()));
      await settleIo(tester);
      await pumpFor(tester, const Duration(seconds: 1));

      await sweep(tester, 'classes');
      await tapText(tester, l10n.history);
      await sweep(tester, 'history');
      await tester.tap(find.text('Maths').hitTestable().first);
      await pumpFor(tester, const Duration(seconds: 1));
      await sweep(tester, 'history detail sheet');
      await dismissTop(tester);
      await pumpFor(tester, const Duration(seconds: 1));

      await tapText(tester, l10n.students);
      await sweep(tester, 'students');
      await tester.tap(find.byTooltip(l10n.addStudent));
      await pumpFor(tester, const Duration(seconds: 1));
      await sweep(tester, 'add student sheet');
      await dismissTop(tester);
      await pumpFor(tester, const Duration(seconds: 1));

      await tapText(tester, l10n.settings);
      await sweep(tester, 'settings');
      await tapText(tester, l10n.duplicateWarning);
      await sweep(tester, 'duplicate window sheet');
      await dismissTop(tester);
      await pumpFor(tester, const Duration(seconds: 1));

      await tapText(tester, l10n.classes);
      await tester.tap(find.byTooltip(l10n.addClass));
      await pumpFor(tester, const Duration(seconds: 1));
      await sweep(tester, 'class editor');
      await dismissTop(tester);
      await pumpFor(tester, const Duration(seconds: 1));

      // Live session with detections, an unrecognised phone and the code card.
      await reveal(tester, find.text('Advanced Computational Thermodynamics'));
      await tester.tap(find.text('Advanced Computational Thermodynamics').first);
      await settleIo(tester, rounds: 4);
      await pumpFor(tester, const Duration(seconds: 1));
      final codeText = tester.widgetList<Text>(find.byType(Text)).firstWhere((t) => RegExp(r'^\d{4}$').hasMatch(t.data ?? ''));
      final now = DateTime.now();
      Uint8List tok(String roll, {String? c}) =>
          BleProtocol.token(BleProtocol.deriveStudentKey(BleProtocol.demoTenantKey, roll), BleProtocol.slotAt(now), code: c);
      ble.emitScan([tok('A001', c: codeText.data), tok('B002', c: codeText.data), tok('ZZZ9', c: '0000')], [-50, -60, -60]);
      await pumpFor(tester, const Duration(seconds: 1));
      await sweep(tester, 'live session');
      await tester.tap(find.text(l10n.add).hitTestable());
      await pumpFor(tester, const Duration(seconds: 1));
      await sweep(tester, 'add-to-session sheet');
      await dismissTop(tester);
      await pumpFor(tester, const Duration(seconds: 1));
      await tester.tap(find.byTooltip(l10n.scanDetails));
      await pumpFor(tester, const Duration(seconds: 1));
      await sweep(tester, 'scan details');
      await dismissTop(tester);
      await pumpFor(tester, const Duration(seconds: 1));
      await tester.tap(find.byTooltip(l10n.cancel));
      await pumpFor(tester, const Duration(seconds: 1));
      expect(tester.takeException(), isNull, reason: 'discard dialog');
      await tapText(tester, l10n.discard);
      await settleIo(tester);
      await unmountApp(tester);
    });

    testWidgets('[$code] student: home, code sheet, history, settings', (tester) async {
      configure(tester, code);
      final semantics = tester.ensureSemantics();
      FakeBleBridge();
      await hive.saveRole(AppUserRole.student);
      await tester.pumpWidget(const ProviderScope(child: BlueMarkApp()));
      await settleIo(tester);
      await pumpFor(tester, const Duration(seconds: 1));
      await sweep(tester, 'student home');

      await reveal(tester, find.bySemanticsLabel(l10n.checkIn));
      await tester.tap(find.bySemanticsLabel(l10n.checkIn).first);
      await pumpFor(tester, const Duration(seconds: 1));
      expect(find.text(l10n.enterCodeTitle), findsOneWidget);
      await sweep(tester, 'class code sheet');
      await dismissTop(tester);
      await pumpFor(tester, const Duration(seconds: 1));

      await tester.tap(find.byTooltip(l10n.myAttendance));
      await pumpFor(tester, const Duration(seconds: 1));
      await sweep(tester, 'student history');
      await tester.tap(find.byType(BackButton).first);
      await pumpFor(tester, const Duration(seconds: 1));

      await tester.tap(find.byTooltip(l10n.settings));
      await pumpFor(tester, const Duration(seconds: 1));
      await sweep(tester, 'student settings');
      await tapText(tester, l10n.language);
      await sweep(tester, 'language sheet');
      await dismissTop(tester);
      await pumpFor(tester, const Duration(seconds: 1));
      await unmountApp(tester);
      semantics.dispose();
    });

    testWidgets('[$code] sign-in and every sign-up role', (tester) async {
      configure(tester, code);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          locale: Locale(code),
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: const AuthScreen(),
        ),
      ));
      await pumpFor(tester, const Duration(seconds: 1));
      await sweep(tester, 'sign in');
      // Empty submit shows inline validation errors.
      await reveal(tester, find.byType(FilledButton));
      await tester.tap(find.byType(FilledButton));
      await pumpFor(tester, const Duration(milliseconds: 500));
      expect(find.text(l10n.errInvalidEmail), findsOneWidget);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, 3000));
      await pumpFor(tester, const Duration(milliseconds: 500));

      await tapText(tester, l10n.createAccount);
      for (final role in [l10n.roleStudent, l10n.roleTeacher, l10n.roleAdmin]) {
        await tapText(tester, role);
        await sweep(tester, 'sign up as $role');
      }
    });
  }
}
