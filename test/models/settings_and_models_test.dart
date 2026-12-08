import 'package:bluetooth_attendance_tracker/core/utils/date_parsing.dart';
import 'package:bluetooth_attendance_tracker/models/active_attendance_session.dart';
import 'package:bluetooth_attendance_tracker/models/app_runtime_settings.dart';
import 'package:bluetooth_attendance_tracker/models/class_room.dart';
import 'package:bluetooth_attendance_tracker/models/student_profile.dart';
import 'package:bluetooth_attendance_tracker/models/tenant_student.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppRuntimeSettings', () {
    test('defaults are sensible', () {
      const s = AppRuntimeSettings();
      expect(s.range, DetectionRange.room);
      expect(s.minRssi, -85);
      expect(s.autoCheckIn, isTrue);
      expect(s.localeCode, isEmpty);
      expect(s.requireClassCode, isTrue, reason: 'anti-proxy on by default');
    });

    test('round-trips through JSON', () {
      const s = AppRuntimeSettings(
        range: DetectionRange.hall,
        duplicateWindowMinutes: 45,
        autoCheckIn: false,
        localeCode: 'ar',
        requireClassCode: false,
      );
      final loaded = AppRuntimeSettings.fromJson(s.toJson());
      expect(loaded.range, DetectionRange.hall);
      expect(loaded.duplicateWindowMinutes, 45);
      expect(loaded.autoCheckIn, isFalse);
      expect(loaded.localeCode, 'ar');
      expect(loaded.requireClassCode, isFalse);
    });

    test('tolerates missing and unknown values', () {
      expect(AppRuntimeSettings.fromJson(null).range, DetectionRange.room);
      expect(AppRuntimeSettings.fromJson(<String, dynamic>{'range': 'galaxy'}).range, DetectionRange.room);
    });

    test('ranges get stricter as they get nearer', () {
      expect(DetectionRange.near.minRssi, greaterThan(DetectionRange.room.minRssi));
      expect(DetectionRange.room.minRssi, greaterThan(DetectionRange.hall.minRssi));
    });
  });

  group('ClassRoom', () {
    test('create() generates unique ids and trims input', () {
      final a = ClassRoom.create(subject: ' Physics ', section: ' B ');
      final b = ClassRoom.create(subject: 'Physics', section: 'B');
      expect(a.id, isNot(b.id));
      expect(a.subject, 'Physics');
      expect(a.label, 'Physics · B');
    });

    test('label without a section is just the subject', () {
      expect(const ClassRoom(id: '1', subject: 'Maths', section: '').label, 'Maths');
    });

    test('initials work for one word, two words and non-Latin scripts', () {
      expect(const ClassRoom(id: '1', subject: 'Biology', section: '').initials, 'BI');
      expect(const ClassRoom(id: '1', subject: 'Computer Networks', section: '').initials, 'CN');
      expect(const ClassRoom(id: '1', subject: 'गणित', section: '').initials, isNotEmpty);
      expect(const ClassRoom(id: '1', subject: '', section: '').initials, '?');
    });

    test('round-trips through JSON', () {
      const c = ClassRoom(id: 'x', subject: 'Art', section: 'C');
      final loaded = ClassRoom.fromJson(c.toJson());
      expect(loaded.id, 'x');
      expect(loaded.label, 'Art · C');
    });
  });

  group('TenantStudent', () {
    test('parses key version and linkage', () {
      final s = TenantStudent.fromJson(<String, dynamic>{
        'rollNumber': 'cse1',
        'name': 'Ana',
        'linkedUserId': 'uid1',
        'bleKeyVersion': 3,
      });
      expect(s.rollNumber, 'CSE1');
      expect(s.isLinked, isTrue);
      expect(s.bleKeyVersion, 3);
    });

    test('unprovisioned and unlinked by default', () {
      final s = TenantStudent.fromJson(<String, dynamic>{'rollNumber': 'A1', 'linkedUserId': ''});
      expect(s.isLinked, isFalse);
      expect(s.bleKeyVersion, 0);
    });
  });

  group('ActiveAttendanceSession', () {
    test('is open only while active and fresh', () {
      final started = DateTime.utc(2026, 1, 1, 9);
      final session = ActiveAttendanceSession(
        id: 's',
        classId: 'c',
        classLabel: 'Maths',
        teacherId: 't',
        teacherName: 'T',
        startedAt: started,
        isActive: true,
      );
      expect(session.isOpenAt(started.add(const Duration(minutes: 5))), isTrue);
      expect(session.isOpenAt(started.add(const Duration(hours: 2))), isFalse);
    });
  });

  group('date parsing', () {
    test('handles strings, DateTime, epoch millis and junk', () {
      expect(parseDateOrNull('2026-01-02T03:04:05Z'), DateTime.utc(2026, 1, 2, 3, 4, 5));
      expect(parseDateOrNull(DateTime.utc(2026)), DateTime.utc(2026));
      expect(parseDateOrNull(0), DateTime.fromMillisecondsSinceEpoch(0));
      expect(parseDateOrNull('nope'), isNull);
      expect(parseDateOrNull(null), isNull);
    });

    test('writes UTC ISO strings', () {
      expect(utcIso(DateTime.utc(2026, 5, 1, 12)), endsWith('Z'));
    });
  });

  test('StudentProfile round-trips', () {
    final p = StudentProfile(rollNumber: 'R1', name: 'Kai', createdAt: DateTime.utc(2026));
    final loaded = StudentProfile.fromJson(p.toJson());
    expect(loaded.rollNumber, 'R1');
    expect(loaded.name, 'Kai');
  });
}
