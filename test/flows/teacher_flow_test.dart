// End-to-end teacher flow in demo mode with the native BLE bridge simulated.
// Students' tokens are generated exactly as their phones would.
import 'dart:typed_data';

import 'package:bluetooth_attendance_tracker/main.dart';
import 'package:bluetooth_attendance_tracker/models/app_runtime_settings.dart';
import 'package:bluetooth_attendance_tracker/models/app_user_role.dart';
import 'package:bluetooth_attendance_tracker/models/class_room.dart';
import 'package:bluetooth_attendance_tracker/services/ble_protocol.dart';
import 'package:bluetooth_attendance_tracker/services/hive_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_ble_bridge.dart';

Uint8List studentToken(String roll, {String? code, DateTime? at}) {
  final key = BleProtocol.deriveStudentKey(BleProtocol.demoTenantKey, roll);
  return BleProtocol.token(key, BleProtocol.slotAt(at ?? DateTime.now()), code: code);
}

/// Reads the rotating class code off the teacher's screen, like a student would.
String visibleClassCode(WidgetTester tester) {
  final codeText = tester.widgetList<Text>(find.byType(Text)).firstWhere(
        (t) => RegExp(r'^\d{4}$').hasMatch(t.data ?? ''),
      );
  return codeText.data!;
}

void main() {
  final hive = HiveService.instance;

  setUpAll(() async {
    await openTestHive();
    await hive.saveRole(AppUserRole.teacher);
    await hive.replaceRoster({'A001': 'Alice Kim', 'B002': 'Bob Lee', 'C003': 'Cara Diaz'});
    await hive.saveClassRooms(const [ClassRoom(id: 'c1', subject: 'Physics', section: 'B')]);
  });

  Future<void> startApp(WidgetTester tester) async {
    usePhoneScreen(tester);
    await tester.pumpWidget(const ProviderScope(child: BlueMarkApp()));
    await settleIo(tester);
    await pumpFor(tester, const Duration(seconds: 1));
  }

  /// Taps the class, answers the duplicate warning if shown, and lets the
  /// session's local writes finish.
  Future<void> enterClass(WidgetTester tester, {bool expectDuplicate = false}) async {
    await tester.tap(find.text('Physics'));
    await pumpFor(tester, const Duration(seconds: 1));
    final duplicate = find.text('Take again');
    expect(duplicate.evaluate().isNotEmpty, expectDuplicate, reason: 'duplicate warning');
    if (expectDuplicate) {
      await tester.tap(duplicate);
      await pumpFor(tester, const Duration(seconds: 1));
    }
    await settleIo(tester, rounds: 4);
    await pumpFor(tester, const Duration(seconds: 1));
  }

  Future<FakeBleBridge> openLiveSession(WidgetTester tester, {bool expectDuplicate = false}) async {
    final ble = FakeBleBridge();
    await startApp(tester);
    expect(find.text('Physics'), findsOneWidget);
    await enterClass(tester, expectDuplicate: expectDuplicate);
    return ble;
  }

  testWidgets('full session: class code gates detection, manual add, save, history', (tester) async {
    final ble = await openLiveSession(tester);

    expect(ble.callsTo('startScan'), isNotEmpty, reason: 'scan starts automatically');
    expect(find.text('Class code'), findsOneWidget);
    expect(find.text('Waiting for students'), findsOneWidget);
    final code = visibleClassCode(tester);
    final wrong = code == '0000' ? '1111' : '0000';

    ble.emitScan(
      [
        studentToken('A001', code: code), // Alice typed the code: counts
        studentToken('B002', code: wrong), // Bob typed a wrong code: doesn't
        studentToken('B002'), // Bob without any code: doesn't
        studentToken('C003', code: code), // Cara is too far away (weak)
        Uint8List(16), // some other BLE device
      ],
      [-60, -61, -62, -99, -40],
    );
    await pumpFor(tester, const Duration(seconds: 1));

    expect(find.text('Alice Kim'), findsOneWidget);
    expect(find.text('Bob Lee'), findsNothing);
    expect(find.text('Cara Diaz'), findsNothing);
    expect(find.textContaining('Not recognized nearby: 2'), findsOneWidget);
    expect(find.text('Done · 1'), findsOneWidget);

    // A replayed token from long ago is rejected too.
    ble.emitScan([studentToken('B002', code: code, at: DateTime.now().subtract(const Duration(minutes: 5)))], [-50]);
    await pumpFor(tester, const Duration(milliseconds: 600));
    expect(find.text('Bob Lee'), findsNothing);

    // Manual add from the roster (search by name).
    await tester.tap(find.text('Add'));
    await pumpFor(tester, const Duration(seconds: 1));
    await tester.enterText(find.byType(TextField).last, 'cara');
    await tester.pump();
    await tester.tap(find.text('Cara Diaz'));
    await pumpFor(tester, const Duration(milliseconds: 600));
    expect(find.text('Cara Diaz'), findsOneWidget);
    expect(find.textContaining('Added manually'), findsOneWidget);
    expect(find.text('Done · 2'), findsOneWidget);

    // Save: returns to Classes immediately, saved locally.
    await tester.tap(find.text('Done · 2'));
    await settleIo(tester, rounds: 5);
    await pumpFor(tester, const Duration(seconds: 1));
    expect(find.text('Saved · 2 present'), findsOneWidget);
    expect(ble.callsTo('stopScan'), isNotEmpty, reason: 'radio off after saving');

    final record = hive.getAttendanceHistory().first;
    expect(record.classLabel, 'Physics · B');
    expect(record.students.map((s) => s.rollNumber).toSet(), {'A001', 'C003'});
    expect(record.students.firstWhere((s) => s.rollNumber == 'A001').source, 'auto');
    expect(record.students.firstWhere((s) => s.rollNumber == 'C003').source, 'manual');
    expect(record.auditLogs.single.action, 'manual_addition');
    expect(record.synced, isFalse, reason: 'demo mode never uploads');

    // History tab shows it.
    await tester.tap(find.text('History'));
    await pumpFor(tester, const Duration(seconds: 1));
    expect(find.text('Physics · B'), findsOneWidget);
    expect(find.textContaining('2 present'), findsWidgets);
  });

  testWidgets('duplicate warning, exclude with undo, and discard confirmation', (tester) async {
    // The previous test saved Physics a moment ago → duplicate warning.
    final ble = await openLiveSession(tester, expectDuplicate: true);

    final code = visibleClassCode(tester);
    ble.emitScan([studentToken('A001', code: code)], [-55]);
    await pumpFor(tester, const Duration(milliseconds: 600));
    expect(find.text('Done · 1'), findsOneWidget);

    // Tap to exclude → count drops, undo restores.
    await tester.tap(find.text('Alice Kim'));
    await pumpFor(tester, const Duration(milliseconds: 400));
    expect(find.textContaining('Excluded'), findsOneWidget);
    expect(find.text('Done · 0'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await pumpFor(tester, const Duration(milliseconds: 400));
    expect(find.text('Done · 1'), findsOneWidget);

    // Closing with detections asks first; cancelling keeps the session.
    await tester.tap(find.byTooltip('Cancel'));
    await pumpFor(tester, const Duration(seconds: 1));
    expect(find.text('Discard attendance?'), findsOneWidget);
    await tester.tap(find.text('Cancel').last);
    await pumpFor(tester, const Duration(milliseconds: 600));
    expect(find.text('Alice Kim'), findsOneWidget);

    await tester.tap(find.byTooltip('Cancel'));
    await pumpFor(tester, const Duration(seconds: 1));
    await tester.tap(find.text('Discard'));
    await settleIo(tester, rounds: 4);
    await pumpFor(tester, const Duration(seconds: 1));
    expect(find.text('Classes'), findsWidgets);
    expect(hive.getAttendanceHistory().length, 1, reason: 'discarded session is not saved');
  });

  testWidgets('Bluetooth off blocks scanning with a clear fix', (tester) async {
    final ble = FakeBleBridge()..adapter = 'off';
    await startApp(tester);
    await enterClass(tester, expectDuplicate: true);

    expect(ble.callsTo('requestEnable'), isNotEmpty);
    expect(ble.callsTo('startScan'), isEmpty);
    expect(find.text('Bluetooth is off.'), findsOneWidget);
    expect(find.text('Turn on'), findsOneWidget);
 
    await unmountApp(tester);
  });

  testWidgets('without a class code requirement, plain tokens are accepted', (tester) async {
    await tester.runAsync(() => hive.saveSettings(const AppRuntimeSettings(requireClassCode: false, duplicateWindowMinutes: 0)));
    final ble = await openLiveSession(tester);

    expect(find.text('Class code'), findsNothing);
    ble.emitScan([studentToken('B002'), studentToken('A001', code: '1234')], [-60, -60]);
    await pumpFor(tester, const Duration(milliseconds: 600));
    expect(find.text('Bob Lee'), findsOneWidget);
    expect(find.text('Alice Kim'), findsNothing, reason: 'code-bound token is not accepted when codes are off');
 
    await unmountApp(tester);
  });
}
