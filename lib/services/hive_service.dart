import 'dart:typed_data';

import 'package:hive_flutter/hive_flutter.dart';

import '../core/utils/app_logger.dart';
import '../models/app_runtime_settings.dart';
import '../models/app_user_role.dart';
import '../models/attendance_record.dart';
import '../models/class_room.dart';
import '../models/student_attendance_status.dart';
import '../models/student_profile.dart';
import 'ble_protocol.dart';

/// A BLE key cached on this device together with the version it belongs to.
class CachedKey {
  const CachedKey({required this.key, required this.version, this.roll});

  final Uint8List key;
  final int version;
  final String? roll;
}

/// Local-first storage. Everything the core flows need is here, so a teacher
/// can take attendance and a student can check in with no connection.
class HiveService {
  HiveService._();

  static final HiveService instance = HiveService._();

  static const String _settingsBoxName = 'settings_box';
  static const String _studentBoxName = 'student_box';
  static const String _classBoxName = 'class_box';
  static const String _attendanceBoxName = 'attendance_box';
  static const String _rosterBoxName = 'student_directory_box';

  static const String _roleKey = 'role';
  static const String _settingsKey = 'runtime_settings';
  static const String _tenantKeyKey = 'tenant_ble_key';
  static const String _studentProfileKey = 'student_profile';
  static const String _studentKeyKey = 'student_ble_key';
  static const String _classListKey = 'class_list';
  static const String _timelinePrefix = 'timeline_';
  static const String _activeSessionPrefix = 'active_session_';

  late Box<dynamic> _settingsBox;
  late Box<dynamic> _studentBox;
  late Box<dynamic> _classBox;
  late Box<dynamic> _attendanceBox;
  late Box<dynamic> _rosterBox;

  bool _initialized = false;

  /// [inMemory] is for tests: boxes live in memory and writes complete
  /// immediately. The app stores everything in the platform documents folder.
  Future<void> init({bool inMemory = false}) async {
    if (_initialized) {
      return;
    }
    if (!inMemory) {
      await Hive.initFlutter();
    }
    Future<Box<dynamic>> open(String name) =>
        inMemory ? Hive.openBox<dynamic>(name, bytes: Uint8List(0)) : Hive.openBox<dynamic>(name);
    final boxes = await Future.wait(<Future<Box<dynamic>>>[
      open(_settingsBoxName),
      open(_studentBoxName),
      open(_classBoxName),
      open(_attendanceBoxName),
      open(_rosterBoxName),
    ]);
    _settingsBox = boxes[0];
    _studentBox = boxes[1];
    _classBox = boxes[2];
    _attendanceBox = boxes[3];
    _rosterBox = boxes[4];
    _initialized = true;
    AppLogger.hive('Hive initialized');
  }

  // ── Role (demo mode only; Firebase mode reads the role from the account) ──

  AppUserRole getRole() => AppUserRoleX.fromValue(_settingsBox.get(_roleKey)?.toString());

  Future<void> saveRole(AppUserRole role) => _settingsBox.put(_roleKey, role.name);

  // ── Settings ──

  AppRuntimeSettings getSettings() {
    final raw = _settingsBox.get(_settingsKey);
    return AppRuntimeSettings.fromJson(raw is Map ? raw : null);
  }

  Future<void> saveSettings(AppRuntimeSettings settings) =>
      _settingsBox.put(_settingsKey, settings.toJson());

  // ── BLE keys ──

  CachedKey? getTenantKey() => _readKey(_settingsBox.get(_tenantKeyKey));

  Future<void> saveTenantKey(Uint8List key, int version) =>
      _settingsBox.put(_tenantKeyKey, <String, dynamic>{
        'key': BleProtocol.encodeKey(key),
        'version': version,
      });

  CachedKey? getStudentKey() => _readKey(_studentBox.get(_studentKeyKey));

  Future<void> saveStudentKey(String roll, Uint8List key, int version) =>
      _studentBox.put(_studentKeyKey, <String, dynamic>{
        'key': BleProtocol.encodeKey(key),
        'version': version,
        'roll': BleProtocol.normalizeRoll(roll),
      });

  Future<void> clearStudentKey() => _studentBox.delete(_studentKeyKey);

  CachedKey? _readKey(Object? raw) {
    if (raw is! Map) {
      return null;
    }
    final key = BleProtocol.decodeKey(raw['key']?.toString());
    if (key == null) {
      return null;
    }
    return CachedKey(
      key: key,
      version: (raw['version'] as num?)?.toInt() ?? 0,
      roll: raw['roll']?.toString(),
    );
  }

  // ── Student profile ──

  StudentProfile? getStudentProfile() {
    final raw = _studentBox.get(_studentProfileKey);
    return raw is Map ? StudentProfile.fromJson(raw) : null;
  }

  Future<void> saveStudentProfile(StudentProfile profile) async {
    await _studentBox.put(_studentProfileKey, profile.toJson());
    await upsertRosterEntry(rollNumber: profile.rollNumber, name: profile.name);
  }

  Future<void> saveStudentTimeline(String rollNumber, List<StudentAttendanceStatus> records) {
    return _studentBox.put(
      '$_timelinePrefix${BleProtocol.normalizeRoll(rollNumber)}',
      records.map((e) => e.toJson()).toList(growable: false),
    );
  }

  List<StudentAttendanceStatus> getStudentTimeline(String rollNumber) {
    final raw = _studentBox.get('$_timelinePrefix${BleProtocol.normalizeRoll(rollNumber)}');
    if (raw is! List) {
      return const <StudentAttendanceStatus>[];
    }
    return raw.whereType<Map>().map(StudentAttendanceStatus.fromJson).toList(growable: false);
  }

  // ── Classes ──

  List<ClassRoom> getClassRooms() {
    final raw = _classBox.get(_classListKey);
    if (raw is! List) {
      return const <ClassRoom>[];
    }
    return raw.whereType<Map>().map(ClassRoom.fromJson).toList(growable: false);
  }

  Future<void> saveClassRooms(List<ClassRoom> classes) {
    return _classBox.put(_classListKey, classes.map((e) => e.toJson()).toList(growable: false));
  }

  // ── Attendance records ──

  Future<void> saveAttendanceRecord(AttendanceRecord record) =>
      _attendanceBox.put(record.id, record.toJson());

  List<AttendanceRecord> getAttendanceHistory() {
    final records = _attendanceBox.values
        .whereType<Map>()
        .map(AttendanceRecord.fromJson)
        .toList();
    records.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return records;
  }

  List<AttendanceRecord> getPendingAttendance() {
    return getAttendanceHistory().where((e) => !e.synced).toList(growable: false);
  }

  AttendanceRecord? latestRecordForClass(String classId) {
    for (final record in getAttendanceHistory()) {
      if (record.classId == classId) {
        return record;
      }
    }
    return null;
  }

  Future<void> markAttendanceSynced(String id, {String? cloudDocId}) async {
    final raw = _attendanceBox.get(id);
    if (raw is! Map) {
      return;
    }
    final updated = AttendanceRecord.fromJson(raw).copyWith(synced: true, cloudDocId: cloudDocId);
    await _attendanceBox.put(id, updated.toJson());
  }

  // ── Active session (survives an app restart mid-session) ──

  Future<void> saveActiveSession({
    required String classId,
    required String sessionId,
    required DateTime startedAt,
  }) {
    return _settingsBox.put('$_activeSessionPrefix$classId', <String, dynamic>{
      'sessionId': sessionId,
      'startedAt': startedAt.toUtc().toIso8601String(),
    });
  }

  ({String sessionId, DateTime startedAt})? getActiveSession(String classId) {
    final raw = _settingsBox.get('$_activeSessionPrefix$classId');
    if (raw is! Map) {
      return null;
    }
    final id = (raw['sessionId'] ?? '').toString();
    final startedAt = DateTime.tryParse((raw['startedAt'] ?? '').toString());
    if (id.isEmpty || startedAt == null) {
      return null;
    }
    return (sessionId: id, startedAt: startedAt);
  }

  Future<void> clearActiveSession(String classId) =>
      _settingsBox.delete('$_activeSessionPrefix$classId');

  // ── Roster (roll → name), cached for offline sessions ──

  Map<String, String> getRoster() {
    final map = <String, String>{};
    for (final key in _rosterBox.keys) {
      final name = _rosterBox.get(key)?.toString();
      if (name != null && name.isNotEmpty) {
        map[key.toString()] = name;
      }
    }
    return map;
  }

  Future<void> upsertRosterEntry({required String rollNumber, required String name}) async {
    final roll = BleProtocol.normalizeRoll(rollNumber);
    if (roll.isEmpty || name.trim().isEmpty) {
      return;
    }
    await _rosterBox.put(roll, name.trim());
  }

  /// Replaces the cached roster with the server copy (removes deleted rolls).
  Future<void> replaceRoster(Map<String, String> records) async {
    await _rosterBox.clear();
    if (records.isEmpty) {
      return;
    }
    await _rosterBox.putAll(<String, String>{
      for (final entry in records.entries)
        BleProtocol.normalizeRoll(entry.key): entry.value.trim(),
    });
  }

  /// Wipes per-user data on sign-out so the next account starts clean.
  Future<void> clearUserData() async {
    await Future.wait(<Future<void>>[
      _studentBox.clear(),
      _rosterBox.clear(),
      _settingsBox.delete(_tenantKeyKey),
    ]);
  }
}
