import 'dart:typed_data';

import 'package:bluetooth_attendance_tracker/services/ble_protocol.dart';
import 'package:flutter_test/flutter_test.dart';

String hex(List<int> bytes) => bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

/// Test vectors generated independently with Python's `hmac` module and
/// verified against the Kotlin implementation (`BlueMarkToken.kt`). If any of
/// these change, Android/iOS students and teachers stop understanding each
/// other — update all three implementations together.
void main() {
  final tenantKey = Uint8List.fromList(List<int>.generate(32, (i) => i));

  group('key derivation', () {
    test('student keys match reference vectors', () {
      expect(
        hex(BleProtocol.deriveStudentKey(tenantKey, 'CSE23A001')),
        '4401ba556a6433a4cf7c9fb619c4f071e7651c7b1e18b9a3cdd07d965211a91c',
      );
      expect(
        hex(BleProtocol.deriveStudentKey(tenantKey, 'ab-12')),
        '6256d32b6176f290dc5bf06d9a89a394d42cc5a10109930b869157fd26f77603',
      );
    });

    test('roll numbers are normalised before derivation', () {
      expect(
        BleProtocol.deriveStudentKey(tenantKey, '  cse23a001 '),
        BleProtocol.deriveStudentKey(tenantKey, 'CSE23A001'),
      );
    });

    test('demo key vector', () {
      expect(
        hex(BleProtocol.deriveStudentKey(BleProtocol.demoTenantKey, 'CSE23A001')),
        'd2d5303bed1cee51a214c1791da0ab48cd9d29060e39a498abdd82ee535ce33d',
      );
    });
  });

  group('tokens', () {
    final cse = BleProtocol.deriveStudentKey(tenantKey, 'CSE23A001');
    final ab = BleProtocol.deriveStudentKey(tenantKey, 'AB-12');

    test('match reference UUIDs for edge-case slots', () {
      expect(BleProtocol.uuidString(BleProtocol.token(cse, 0)), 'B14D028C-233C-EA88-E0D3-FC02AAB6C004');
      expect(BleProtocol.uuidString(BleProtocol.token(cse, 57000000)), 'B14D0228-720C-33BB-371F-E0E5F510BD9A');
      expect(BleProtocol.uuidString(BleProtocol.token(cse, 0xFFFFFFFF)), 'B14D02F0-0080-210C-36A2-7700C2FD39B1');
      expect(BleProtocol.uuidString(BleProtocol.token(ab, 0)), 'B14D02D1-8876-27A6-1080-73A0F16E7AC3');
      expect(BleProtocol.uuidString(BleProtocol.token(ab, 57000000)), 'B14D025B-C5BC-0A79-0702-00BF1CCE07A5');
    });

    test('demo token vector', () {
      final key = BleProtocol.deriveStudentKey(BleProtocol.demoTenantKey, 'CSE23A001');
      expect(BleProtocol.uuidString(BleProtocol.token(key, 12345)), 'B14D0233-B00A-7B94-2332-E12205AB3D13');
    });

    test('are 16 bytes with the v2 magic prefix', () {
      final token = BleProtocol.token(cse, 42);
      expect(token.length, 16);
      expect(BleProtocol.hasMagic(token), isTrue);
      expect(BleProtocol.hasMagic(token.sublist(0, 15)), isFalse);
      expect(BleProtocol.hasMagic(Uint8List(16)), isFalse);
    });

    test('rotate every slot', () {
      expect(BleProtocol.token(cse, 100), isNot(equals(BleProtocol.token(cse, 101))));
    });

    test('UUID string round-trips', () {
      final token = BleProtocol.token(cse, 7);
      expect(BleProtocol.bytesFromUuid(BleProtocol.uuidString(token)), token);
      expect(BleProtocol.bytesFromUuid('not-a-uuid'), isNull);
    });

    test('slots are 30 seconds wide', () {
      final t0 = DateTime.fromMillisecondsSinceEpoch(30000 * 1000);
      expect(BleProtocol.slotAt(t0), 1000);
      expect(BleProtocol.slotAt(t0.add(const Duration(seconds: 29))), 1000);
      expect(BleProtocol.slotAt(t0.add(const Duration(seconds: 30))), 1001);
    });
  });

  group('EidResolver', () {
    final now = DateTime.utc(2026, 12, 8, 10, 0, 15);
    final slot = BleProtocol.slotAt(now);
    final resolver = EidResolver.fromTenantKey(tenantKey, <String>['CSE23A001', 'ab-12']);

    Uint8List tokenFor(String roll, int s) =>
        BleProtocol.token(BleProtocol.deriveStudentKey(tenantKey, roll), s);

    test('resolves current tokens to the roll number', () {
      expect(resolver.rosterSize, 2);
      expect(resolver.resolve(tokenFor('CSE23A001', slot), now: now), 'CSE23A001');
      expect(resolver.resolve(tokenFor('AB-12', slot), now: now), 'AB-12');
    });

    test('accepts one slot of clock drift either way', () {
      expect(resolver.resolve(tokenFor('CSE23A001', slot - 1), now: now), 'CSE23A001');
      expect(resolver.resolve(tokenFor('CSE23A001', slot + 1), now: now), 'CSE23A001');
    });

    test('rejects replayed (old) and future tokens', () {
      expect(resolver.resolve(tokenFor('CSE23A001', slot - 2), now: now), isNull);
      expect(resolver.resolve(tokenFor('CSE23A001', slot + 2), now: now), isNull);
    });

    test('rejects students not on the roster', () {
      expect(resolver.resolve(tokenFor('INTRUDER', slot), now: now), isNull);
    });

    test('rejects tokens made with a different institution key', () {
      final otherKey = Uint8List.fromList(List<int>.filled(32, 7));
      final forged = BleProtocol.token(BleProtocol.deriveStudentKey(otherKey, 'CSE23A001'), slot);
      expect(resolver.resolve(forged, now: now), isNull);
    });

    test('rejects non-BlueMark data', () {
      expect(resolver.resolve(Uint8List(16), now: now), isNull);
      expect(resolver.resolve(Uint8List(3), now: now), isNull);
    });

    test('keeps working as time advances', () {
      final later = now.add(const Duration(minutes: 5));
      final laterSlot = BleProtocol.slotAt(later);
      expect(resolver.resolve(tokenFor('AB-12', laterSlot), now: later), 'AB-12');
      expect(resolver.resolve(tokenFor('AB-12', slot), now: later), isNull);
    });
  });

  group('class code (anti-proxy)', () {
    final cse = BleProtocol.deriveStudentKey(tenantKey, 'CSE23A001');
    final secret = Uint8List.fromList(List<int>.generate(16, (i) => i));

    test('code-bound tokens match reference vectors (shared with Kotlin)', () {
      expect(BleProtocol.uuidString(BleProtocol.token(cse, 57000000, code: '4821')), 'B14D0212-EEB3-03A0-8777-9F95DBA4AEE7');
      expect(BleProtocol.uuidString(BleProtocol.token(cse, 0, code: '0007')), 'B14D028D-0FDD-668A-B792-BFB12F48EA3C');
    });

    test('an empty code is the same as no code', () {
      expect(BleProtocol.token(cse, 5, code: ''), BleProtocol.token(cse, 5));
    });

    test('session codes match reference vectors and are always 4 digits', () {
      expect(
        [0, 1, 57000000, 0xFFFFFFFF].map((s) => BleProtocol.sessionCode(secret, s)).toList(),
        ['6574', '9782', '1231', '9080'],
      );
      for (var slot = 0; slot < 500; slot++) {
        expect(BleProtocol.codePattern.hasMatch(BleProtocol.sessionCode(secret, slot)), isTrue);
      }
    });

    test('codes rotate and differ between sessions', () {
      final other = Uint8List.fromList(List<int>.filled(16, 9));
      final a = List.generate(20, (s) => BleProtocol.sessionCode(secret, s));
      final b = List.generate(20, (s) => BleProtocol.sessionCode(other, s));
      expect(a.toSet().length, greaterThan(15));
      expect(a, isNot(equals(b)));
    });

    test('valid codes cover the last 3 rotations (≈90 s to type)', () {
      final now = DateTime.utc(2026, 12, 8, 10, 0, 45);
      final slot = BleProtocol.slotAt(now);
      expect(BleProtocol.validSessionCodes(secret, now), [
        BleProtocol.sessionCode(secret, slot),
        BleProtocol.sessionCode(secret, slot - 1),
        BleProtocol.sessionCode(secret, slot - 2),
      ]);
    });

    test('resolver accepts only tokens bound to a currently valid code', () {
      final now = DateTime.utc(2026, 12, 8, 10, 0, 15);
      final slot = BleProtocol.slotAt(now);
      final resolver = EidResolver.fromTenantKey(tenantKey, ['CSE23A001']);
      final codes = BleProtocol.validSessionCodes(secret, now);
      final good = BleProtocol.token(cse, slot, code: codes.first);
      final stale = BleProtocol.token(cse, slot, code: BleProtocol.sessionCode(secret, slot - 5));
      final none = BleProtocol.token(cse, slot);
      expect(resolver.resolve(good, now: now, codes: codes), 'CSE23A001');
      expect(resolver.resolve(stale, now: now, codes: codes), isNull, reason: 'code from 2.5 min ago');
      expect(resolver.resolve(none, now: now, codes: codes), isNull, reason: 'no code typed');
      expect(resolver.resolve(good, now: now), isNull, reason: 'code tokens are not plain tokens');
      expect(resolver.resolve(none, now: now), 'CSE23A001');
    });

    test('teacher lookup table for 600 students builds fast enough', () {
      final rolls = List.generate(600, (i) => 'S${i.toString().padLeft(4, '0')}');
      final resolver = EidResolver.fromTenantKey(tenantKey, rolls);
      final now = DateTime.now();
      final codes = BleProtocol.validSessionCodes(secret, now);
      final sw = Stopwatch()..start();
      final token = BleProtocol.token(BleProtocol.deriveStudentKey(tenantKey, 'S0599'), BleProtocol.slotAt(now), code: codes[1]);
      expect(resolver.resolve(token, now: now, codes: codes), 'S0599');
      sw.stop();
      // 600 × 3 slots × 3 codes = 5 400 HMACs, rebuilt once per 30 s.
      expect(sw.elapsedMilliseconds, lessThan(1500), reason: 'took ${sw.elapsedMilliseconds} ms');
      // Subsequent lookups in the same slot are table hits.
      final sw2 = Stopwatch()..start();
      for (var i = 0; i < 1000; i++) {
        resolver.resolve(token, now: now, codes: codes);
      }
      expect(sw2.elapsedMilliseconds, lessThan(200));
    });
  });

  group('key encoding', () {
    test('round-trips through base64', () {
      final encoded = BleProtocol.encodeKey(tenantKey);
      expect(BleProtocol.decodeKey(encoded), tenantKey);
    });

    test('rejects empty, short and malformed keys', () {
      expect(BleProtocol.decodeKey(null), isNull);
      expect(BleProtocol.decodeKey(''), isNull);
      expect(BleProtocol.decodeKey('AAAA'), isNull);
      expect(BleProtocol.decodeKey('%%%'), isNull);
    });
  });

  test('roll pattern', () {
    expect(BleProtocol.rollPattern.hasMatch('CSE23A001'), isTrue);
    expect(BleProtocol.rollPattern.hasMatch('A1'), isTrue);
    expect(BleProtocol.rollPattern.hasMatch('A'), isFalse);
    expect(BleProtocol.rollPattern.hasMatch('CSE 23'), isFalse);
    expect(BleProtocol.rollPattern.hasMatch('A/B'), isFalse);
  });
}
