import 'dart:async';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/utils/app_logger.dart';
import '../../../models/attendance_record.dart';
import '../../../models/class_room.dart';
import '../../../services/ble_protocol.dart';
import '../../../services/firebase_service.dart';
import '../../../services/hive_service.dart';

/// Everything a teacher device needs to verify students, from cache if the
/// network is unavailable.
class TeacherPrep {
  const TeacherPrep({required this.tenantKey, required this.roster, required this.isDemo});

  final CachedKey? tenantKey;

  /// roll → display name
  final Map<String, String> roster;
  final bool isDemo;

  EidResolver? buildResolver() {
    final key = tenantKey;
    return key == null ? null : EidResolver.fromTenantKey(key.key, roster.keys);
  }
}

class AttendanceRepository {
  AttendanceRepository({
    required HiveService hiveService,
    required FirebaseService firebaseService,
    required Connectivity connectivity,
  })  : _hive = hiveService,
        _firebase = firebaseService,
        _connectivity = connectivity;

  final HiveService _hive;
  final FirebaseService _firebase;
  final Connectivity _connectivity;

  final StreamController<void> _changes = StreamController<void>.broadcast();
  StreamSubscription<List<ConnectivityResult>>? _connectivitySubscription;
  Future<int>? _inFlightSync;

  // ── Sync ──

  void startAutoSync() {
    unawaited(syncPendingRecords());
    try {
      _connectivitySubscription ??= _connectivity.onConnectivityChanged.listen(
        (results) {
          if (results.any((r) => r != ConnectivityResult.none)) {
            unawaited(syncPendingRecords());
          }
        },
        onError: (Object error) => AppLogger.attendanceError('Connectivity updates unavailable', error),
      );
    } catch (error) {
      AppLogger.attendanceError('Connectivity updates unavailable', error);
    }
  }

  Future<void> dispose() async {
    await _connectivitySubscription?.cancel();
    await _changes.close();
  }

  /// Uploads unsynced records. Single-flight: concurrent callers share one run.
  /// Each upload is time-boxed, so an offline device never blocks the UI.
  Future<int> syncPendingRecords() {
    if (!_firebase.isEnabled || _firebase.currentAuthUser == null) {
      return Future<int>.value(0);
    }
    return _inFlightSync ??= _syncOnce().whenComplete(() => _inFlightSync = null);
  }

  Future<int> _syncOnce() async {
    var synced = 0;
    for (final record in _hive.getPendingAttendance()) {
      try {
        final cloudId = await _firebase.syncAttendanceRecord(record).timeout(AppConstants.syncTimeout);
        if (cloudId != null) {
          await _hive.markAttendanceSynced(record.id, cloudDocId: cloudId);
          synced += 1;
        }
      } on TimeoutException {
        AppLogger.attendance('Sync timed out (offline?); will retry later');
        break;
      } catch (error, stackTrace) {
        AppLogger.attendanceError('Failed to sync ${record.id}', error, stackTrace);
      }
    }
    if (synced > 0) {
      _notify();
    }
    return synced;
  }

  void _notify() {
    if (!_changes.isClosed) {
      _changes.add(null);
    }
  }

  // ── History ──

  Stream<List<AttendanceRecord>> watchHistory() async* {
    yield _hive.getAttendanceHistory();
    await for (final _ in _changes.stream) {
      yield _hive.getAttendanceHistory();
    }
  }

  // ── Teacher preparation (key + roster) ──

  /// Loads the institution key and roster, and provisions keys for new
  /// students. Falls back to the cached copies when offline.
  Future<TeacherPrep> prepareTeacher() async {
    if (!_firebase.isEnabled) {
      return TeacherPrep(
        tenantKey: CachedKey(key: BleProtocol.demoTenantKey, version: 0),
        roster: _hive.getRoster(),
        isDemo: true,
      );
    }

    var key = _hive.getTenantKey();
    var roster = _hive.getRoster();
    try {
      final fresh = await _firebase.ensureTenantKey().timeout(AppConstants.syncTimeout);
      key = fresh;
      await _hive.saveTenantKey(fresh.key, fresh.version);

      final students = await _firebase.fetchRoster().timeout(AppConstants.syncTimeout);
      roster = <String, String>{
        for (final s in students) s.rollNumber: s.name.isEmpty ? s.rollNumber : s.name,
      };
      await _hive.replaceRoster(roster);

      unawaited(
        _firebase.provisionStudentKeys(students, fresh).timeout(AppConstants.syncTimeout).catchError(
          (Object error) {
            AppLogger.firebaseError('Key provisioning deferred', error);
            return 0;
          },
        ),
      );
    } catch (error, stackTrace) {
      AppLogger.firebaseError('Teacher prep using cached data', error, stackTrace);
    }
    return TeacherPrep(tenantKey: key, roster: roster, isDemo: false);
  }

  // ── Sessions ──

  AttendanceRecord? recentRecordFor(String classId, int windowMinutes) {
    if (windowMinutes <= 0) {
      return null;
    }
    final latest = _hive.latestRecordForClass(classId);
    if (latest == null) {
      return null;
    }
    final age = DateTime.now().difference(latest.createdAt);
    return age.inMinutes < windowMinutes ? latest : null;
  }

  /// Starts (or resumes, after an app restart) a session for [classRoom].
  /// The cloud "attendance is open" marker is best-effort and never blocks.
  Future<String> beginSession(ClassRoom classRoom, {bool requiresCode = false}) async {
    final now = DateTime.now();
    final existing = _hive.getActiveSession(classRoom.id);
    if (existing != null && now.difference(existing.startedAt) < AppConstants.maxScanDuration * 1.5) {
      return existing.sessionId;
    }

    final random = Random.secure().nextInt(1 << 32).toRadixString(36);
    final sessionId = 's_${now.millisecondsSinceEpoch.toRadixString(36)}$random';
    await _hive.saveActiveSession(classId: classRoom.id, sessionId: sessionId, startedAt: now);
    unawaited(_bestEffort(_firebase.openSession(
      sessionId: sessionId,
      classId: classRoom.id,
      classLabel: classRoom.label,
      startedAt: now,
      requiresCode: requiresCode,
    )));
    return sessionId;
  }

  /// Best-effort "teacher sees you" notice for newly detected students.
  Future<void> publishSeen(String sessionId, Iterable<String> rolls) =>
      _bestEffort(_firebase.markSeen(sessionId, rolls));

  Future<void> abandonSession(ClassRoom classRoom, String sessionId) async {
    await _hive.clearActiveSession(classRoom.id);
    unawaited(_bestEffort(_firebase.closeSession(sessionId)));
  }

  /// Saves locally and returns immediately; uploading happens in the
  /// background (and again whenever connectivity returns).
  Future<AttendanceRecord> saveAttendance({
    required ClassRoom classRoom,
    required String sessionId,
    required List<AttendanceStudent> students,
    List<AttendanceAuditLog> auditLogs = const <AttendanceAuditLog>[],
  }) async {
    final record = AttendanceRecord(
      id: sessionId,
      sessionId: sessionId,
      classId: classRoom.id,
      classLabel: classRoom.label,
      createdAt: DateTime.now(),
      teacherId: _firebase.currentUid,
      students: students,
      auditLogs: auditLogs,
      synced: false,
    );
    AppLogger.attendance('saveAttendance: $sessionId, ${students.length} present');
    await _hive.saveAttendanceRecord(record);
    await _hive.clearActiveSession(classRoom.id);
    _notify();
    unawaited(syncPendingRecords());
    return record;
  }

  Future<void> _bestEffort(Future<void> operation) async {
    try {
      await operation.timeout(AppConstants.syncTimeout);
    } catch (error) {
      AppLogger.firebaseError('Best-effort cloud update skipped', error);
    }
  }
}
