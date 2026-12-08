// On-device integration test of the real Firebase paths (Auth + Firestore +
// deployed rules), using disposable accounts in a throw-away institution.
//
//   flutter test integration_test/firebase_flow_test.dart -d <device>
//
// Needs android/app/google-services.json for a project with the rules
// deployed. The test deletes the accounts it creates; Firestore documents
// under tenants/QA* can be removed with `firebase firestore:delete -r`.
import 'dart:async';

import 'package:bluetooth_attendance_tracker/features/attendance/repository/attendance_repository.dart';
import 'package:bluetooth_attendance_tracker/models/app_user_role.dart';
import 'package:bluetooth_attendance_tracker/models/attendance_record.dart';
import 'package:bluetooth_attendance_tracker/services/ble_protocol.dart';
import 'package:bluetooth_attendance_tracker/services/firebase_service.dart';
import 'package:bluetooth_attendance_tracker/services/hive_service.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const _timeout = Duration(seconds: 30);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  final stamp = DateTime.now().millisecondsSinceEpoch.toRadixString(36).toUpperCase();
  final tenant = 'QA$stamp';
  final password = 'Qa-$stamp-pass!';
  String email(String who) => '$who.${tenant.toLowerCase()}@bluemark-qa.invalid';
  final created = <String>[];

  final fb = FirebaseService.instance;

  Future<void> signInAs(String who) async {
    await fb.signOut();
    await fb.signIn(email: email(who), password: password);
  }

  Future<T> first<T>(Stream<T> stream, bool Function(T) test) => stream.firstWhere(test).timeout(_timeout);

  setUpAll(() async {
    await HiveService.instance.init(inMemory: true);
    await fb.init();
  });

  tearDownAll(() async {
    // Remove every auth account this run created.
    for (final who in created) {
      try {
        await fb.signOut();
        await fb.signIn(email: email(who), password: password);
        await FirebaseAuth.instance.currentUser?.delete();
      } catch (_) {}
    }
    await fb.signOut();
    // ignore: avoid_print
    print('QA institution used: $tenant');
  });

  testWidgets('live Firebase: sign-up, approval, keys, session, sync, receipts', (tester) async {
    expect(fb.isEnabled, isTrue, reason: 'google-services.json must be present');

    // ── Sign-up ──
    await fb.register(email: email('admin'), password: password, displayName: 'QA Admin', tenantId: tenant, role: AppUserRole.admin);
    created.add('admin');
    expect((await fb.context())!.role, AppUserRole.admin);

    await fb.signOut();
    await fb.register(email: email('teacher'), password: password, displayName: 'QA Teacher', tenantId: tenant, role: AppUserRole.teacher);
    created.add('teacher');
    expect((await fb.context())!.role, AppUserRole.pendingTeacher, reason: 'teachers start pending');

    await fb.signOut();
    await fb.register(
      email: email('alice'), password: password, displayName: 'Alice QA', tenantId: tenant,
      role: AppUserRole.student, rollNumber: 'a1',
    );
    created.add('alice');
    expect((await fb.context())!.rollNumber, 'A1');

    // Someone else typing Alice's roll number is refused and rolled back.
    await fb.signOut();
    await expectLater(
      fb.register(email: email('mallory'), password: password, displayName: 'M', tenantId: tenant, role: AppUserRole.student, rollNumber: 'A1'),
      throwsA(isA<AppFailure>().having((f) => f.code, 'code', 'roll-taken')),
    );
    expect(FirebaseAuth.instance.currentUser, isNull, reason: 'failed sign-up must be rolled back');

    // Joining an institution that doesn't exist is refused.
    await expectLater(
      fb.register(email: email('lost'), password: password, displayName: 'L', tenantId: '${tenant}X', role: AppUserRole.student, rollNumber: 'L1'),
      throwsA(isA<AppFailure>().having((f) => f.code, 'code', 'institution-not-found')),
    );

    // Wrong password gives the friendly error.
    await expectLater(
      fb.signIn(email: email('alice'), password: 'nope-nope'),
      throwsA(isA<AppFailure>().having((f) => f.code, 'code', 'wrong-credentials')),
    );

    // ── Admin approves the teacher ──
    await signInAs('admin');
    final teacherUid = (await first(fb.watchTenantUsers(), (u) => u.any((x) => x.role == AppUserRole.pendingTeacher)))
        .firstWhere((x) => x.role == AppUserRole.pendingTeacher)
        .uid;
    await fb.updateUserRole(userId: teacherUid, role: AppUserRole.teacher);
    await fb.ensureTenantDocument();
    final stats = await fb.fetchTenantStats();
    expect(stats.students, 1);
    expect(stats.staff, greaterThanOrEqualTo(2));

    // ── Teacher device: key, roster, provisioning, session ──
    await signInAs('teacher');
    expect((await fb.context())!.role, AppUserRole.teacher);
    final repo = AttendanceRepository(hiveService: HiveService.instance, firebaseService: fb, connectivity: Connectivity());
    final prep = await repo.prepareTeacher();
    expect(prep.tenantKey, isNotNull);
    expect(prep.roster.keys, contains('A1'));
    final roster = await fb.fetchRoster();
    await fb.provisionStudentKeys(roster, prep.tenantKey!);
    expect((await fb.fetchRoster()).single.bleKeyVersion, prep.tenantKey!.version);

    final sessionId = 's_qa_$stamp';
    await fb.openSession(sessionId: sessionId, classId: 'c1', classLabel: 'QA Physics', startedAt: DateTime.now(), requiresCode: true);
    await fb.markSeen(sessionId, ['A1']);

    // ── Student device: key arrives, token verifies, "seen" arrives ──
    await signInAs('alice');
    final open = await first(fb.watchOpenSessions(), (s) => s.any((x) => x.id == sessionId));
    expect(open.firstWhere((x) => x.id == sessionId).requiresCode, isTrue);
    final key = await first(fb.watchOwnStudentKey('A1'), (k) => k != null);
    final now = DateTime.now();
    final token = BleProtocol.token(key!.key, BleProtocol.slotAt(now), code: '4821');
    expect(prep.buildResolver()!.resolve(token, now: now, codes: ['4821']), 'A1',
        reason: "the student's provisioned key must match the teacher's derivation");
    expect(await first(fb.watchSeen(sessionId, 'A1'), (seen) => seen), isTrue);

    // ── Teacher saves; student sees "present" and a receipt ──
    await signInAs('teacher');
    final record = AttendanceRecord(
      id: sessionId, sessionId: sessionId, classId: 'c1', classLabel: 'QA Physics', createdAt: DateTime.now(),
      teacherId: fb.currentUid, synced: false,
      students: [AttendanceStudent(rollNumber: 'A1', name: 'Alice QA', rssi: -60, detectedAt: DateTime.now())],
    );
    expect(await fb.syncAttendanceRecord(record), sessionId);

    await signInAs('alice');
    final status = await first(fb.watchStudentStatus('A1'), (s) => s != null);
    expect(status!.isPresent, isTrue);
    expect(status.sessionId, sessionId);
    final timeline = await first(fb.watchStudentTimeline('A1'), (t) => t.isNotEmpty);
    expect(timeline.single.classLabel, 'QA Physics');
    final after = await first(fb.watchOpenSessions(), (s) => true);
    expect(after.any((x) => x.id == sessionId), isFalse, reason: 'saving closes the session');
  });
}
