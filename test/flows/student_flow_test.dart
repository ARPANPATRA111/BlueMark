// End-to-end student flow in demo mode (no Firebase), with the native BLE
// bridge simulated at the platform-channel boundary.

import 'package:bluetooth_attendance_tracker/main.dart';
import 'package:bluetooth_attendance_tracker/services/ble_protocol.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_ble_bridge.dart';

void main() {

  setUpAll(() async {
    await openTestHive();
  });

  testWidgets('student sets up once, enters the class code and broadcasts a verifiable token', (tester) async {
    usePhoneScreen(tester);
    // Created inside the test so its callbacks run on the tester's fake clock.
    final ble = FakeBleBridge();
    await tester.pumpWidget(const ProviderScope(child: BlueMarkApp()));
    await settleIo(tester);

    // Demo start: pick Student, fill the one-time form.
    expect(find.text('Try BlueMark'), findsWidgets);
    await tester.tap(find.text('Student'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Full name'), 'Priya Sharma');
    await tester.enterText(find.widgetWithText(TextFormField, 'Roll number'), 'cse23a001');
    await tester.tap(find.text('Continue'));
    await settleIo(tester);
    await tester.pumpAndSettle();

    // Home: greeted by first name, one big button.
    expect(find.text('Priya'), findsWidgets);
    expect(find.text('Tap when your teacher starts attendance.'), findsOneWidget);

    // Check in → the class-code sheet (no session info in demo mode, so the
    // student may also skip).
    await tester.tap(find.bySemanticsLabel('Check in').first);
    await tester.pumpAndSettle();
    expect(find.text('Enter class code'), findsOneWidget);
    expect(find.text('No code shown'), findsOneWidget);

    // Typing the 4th digit submits automatically.
    await tester.enterText(find.byType(TextField).last, '4821');
    await pumpFor(tester, const Duration(seconds: 1));

    final start = ble.callsTo('startAdvertising').single;
    final args = Map<String, Object?>.from(start.arguments as Map);
    expect(args['classCode'], '4821');
    expect(args['durationSeconds'], 180);
    expect(args['slotSeconds'], BleProtocol.slotSeconds);

    // The key handed to the radio is this student's derived key…
    final expectedKey = BleProtocol.deriveStudentKey(BleProtocol.demoTenantKey, 'CSE23A001');
    expect(args['studentKey'], expectedKey);

    // …and the token the radio derives from it verifies on a teacher's phone
    // only together with the class code.
    final resolver = EidResolver.fromTenantKey(BleProtocol.demoTenantKey, ['CSE23A001']);
    final now = DateTime.now();
    final token = BleProtocol.token(expectedKey, BleProtocol.slotAt(now), code: '4821');
    expect(resolver.resolve(token, now: now, codes: ['4821', '1111']), 'CSE23A001');
    expect(resolver.resolve(token, now: now), isNull);
    expect(resolver.resolve(token, now: now, codes: ['0000']), isNull);

    // Broadcasting UI.
    expect(find.text('Checking in…'), findsWidgets);
    expect(find.text('Stop'), findsOneWidget);

    // Stop turns the radio off.
    await tester.tap(find.text('Stop'));
    await pumpFor(tester, const Duration(milliseconds: 500));
    expect(ble.callsTo('stopAdvertising'), isNotEmpty);
    expect(find.text('Stop'), findsNothing);
  });

  testWidgets('Bluetooth off shows a clear fix instead of failing silently', (tester) async {
    usePhoneScreen(tester);
    // Created inside the test so its callbacks run on the tester's fake clock.
    final ble = FakeBleBridge();
    ble.adapter = 'off';
    await tester.pumpWidget(const ProviderScope(child: BlueMarkApp()));
    await settleIo(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Check in').first);
    await tester.pumpAndSettle();
    // "No code shown" path: broadcast without a code.
    await tester.tap(find.text('No code shown'));
    await pumpFor(tester, const Duration(seconds: 1));

    expect(ble.callsTo('requestEnable'), isNotEmpty);
    expect(ble.callsTo('startAdvertising'), isEmpty);
    expect(find.text('Turn on Bluetooth to check in.'), findsOneWidget);
    expect(find.text('Turn on'), findsOneWidget);
  });

  testWidgets('dismissing the code sheet does not start the radio', (tester) async {
    usePhoneScreen(tester);
    // Created inside the test so its callbacks run on the tester's fake clock.
    final ble = FakeBleBridge();
    await tester.pumpWidget(const ProviderScope(child: BlueMarkApp()));
    await settleIo(tester);
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Check in').first);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    expect(ble.callsTo('startAdvertising'), isEmpty);
  });
}
