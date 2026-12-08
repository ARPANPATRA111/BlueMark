import 'dart:typed_data';

import 'package:bluetooth_attendance_tracker/services/attendance_scanner.dart';
import 'package:bluetooth_attendance_tracker/services/ble_protocol.dart';
import 'package:bluetooth_attendance_tracker/services/ble_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final tenantKey = Uint8List.fromList(List<int>.generate(32, (i) => 255 - i));
  late DateTime now;
  late AttendanceScanner scanner;

  Uint8List tokenFor(String roll) =>
      BleProtocol.token(BleProtocol.deriveStudentKey(tenantKey, roll), BleProtocol.slotAt(now));

  ScanBatch batch(List<(Uint8List, int)> items) =>
      ScanBatch([for (final i in items) i.$1], [for (final i in items) i.$2]);

  setUp(() {
    now = DateTime.utc(2026, 12, 8, 9, 0, 5);
    scanner = AttendanceScanner(
      resolver: EidResolver.fromTenantKey(tenantKey, <String>['S001', 'S002', 'S003']),
      minRssi: -85,
      clock: () => now,
    );
  });

  test('adds verified students once and reports new arrivals', () {
    expect(scanner.ingest(batch([(tokenFor('S001'), -60)])), isTrue);
    expect(scanner.ingest(batch([(tokenFor('S001'), -55)])), isFalse);
    expect(scanner.detected.map((s) => s.rollNumber), ['S001']);
    expect(scanner.detected.single.bestRssi, -55);
  });

  test('ignores signals weaker than the detection range', () {
    expect(scanner.ingest(batch([(tokenFor('S002'), -90)])), isFalse);
    expect(scanner.detected, isEmpty);
    scanner.minRssi = -95;
    expect(scanner.ingest(batch([(tokenFor('S002'), -90)])), isTrue);
  });

  test('students stay present after they go quiet (sticky)', () {
    scanner.ingest(batch([(tokenFor('S001'), -60)]));
    now = now.add(const Duration(minutes: 5));
    final student = scanner.detected.single;
    expect(scanner.isNearby(student), isFalse);
    expect(scanner.contains('S001'), isTrue);
  });

  test('keeps first-seen order', () {
    scanner.ingest(batch([(tokenFor('S002'), -60)]));
    now = now.add(const Duration(seconds: 1));
    scanner.ingest(batch([(tokenFor('S001'), -60), (tokenFor('S002'), -50)]));
    expect(scanner.detected.map((s) => s.rollNumber), ['S002', 'S001']);
  });

  test('counts unrecognised BlueMark phones without adding them', () {
    final stranger = BleProtocol.token(BleProtocol.deriveStudentKey(tenantKey, 'NOT_ON_ROSTER'), BleProtocol.slotAt(now));
    expect(scanner.ingest(batch([(stranger, -60)])), isFalse);
    expect(scanner.detected, isEmpty);
    expect(scanner.unrecognizedCount, 1);
    now = now.add(const Duration(seconds: 30));
    expect(scanner.unrecognizedCount, 0);
  });

  test('records the last signal time', () {
    expect(scanner.lastSignalAt, isNull);
    scanner.ingest(batch([(tokenFor('S003'), -70)]));
    expect(scanner.lastSignalAt, now);
  });

  test('with a class code required, only code-bound tokens count', () {
    final secret = Uint8List.fromList(List<int>.filled(16, 3));
    final gated = AttendanceScanner(
      resolver: EidResolver.fromTenantKey(tenantKey, <String>['S001', 'S002']),
      minRssi: -85,
      validCodes: (t) => BleProtocol.validSessionCodes(secret, t),
      clock: () => now,
    );
    final code = BleProtocol.sessionCode(secret, BleProtocol.slotAt(now));
    final key1 = BleProtocol.deriveStudentKey(tenantKey, 'S001');
    final key2 = BleProtocol.deriveStudentKey(tenantKey, 'S002');
    expect(gated.ingest(batch([(BleProtocol.token(key1, BleProtocol.slotAt(now), code: code), -60)])), isTrue);
    expect(gated.ingest(batch([(BleProtocol.token(key2, BleProtocol.slotAt(now)), -60)])), isFalse);
    expect(gated.detected.map((s) => s.rollNumber), ['S001']);
    expect(gated.unrecognizedCount, 1);
  });
}
