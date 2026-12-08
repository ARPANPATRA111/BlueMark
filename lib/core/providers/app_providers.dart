import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/attendance/repository/attendance_repository.dart';
import '../../models/active_attendance_session.dart';
import '../../models/app_runtime_settings.dart';
import '../../models/app_user.dart';
import '../../models/app_user_role.dart';
import '../../models/attendance_record.dart';
import '../../models/class_room.dart';
import '../../models/student_attendance_status.dart';
import '../../models/student_profile.dart';
import '../../models/tenant_student.dart';
import '../../services/ble_service.dart';
import '../../services/firebase_service.dart';
import '../../services/hive_service.dart';
import '../../services/permission_service.dart';

// ── Services ──
final hiveServiceProvider = Provider<HiveService>((ref) => HiveService.instance);
final firebaseServiceProvider = Provider<FirebaseService>((ref) => FirebaseService.instance);
final bleServiceProvider = Provider<BleService>((ref) => BleService.instance);
final permissionServiceProvider = Provider<PermissionService>((ref) => PermissionService());

final attendanceRepositoryProvider = Provider<AttendanceRepository>((ref) {
  return AttendanceRepository(
    hiveService: ref.read(hiveServiceProvider),
    firebaseService: ref.read(firebaseServiceProvider),
    connectivity: Connectivity(),
  );
});

/// Opens local storage and Firebase. Nothing network-bound blocks startup.
final appBootstrapProvider = FutureProvider<void>((ref) async {
  await ref.read(hiveServiceProvider).init();
  await ref.read(firebaseServiceProvider).init();
  ref.read(attendanceRepositoryProvider).startAutoSync();
});

// ── Auth ──
final authStateProvider = StreamProvider<User?>((ref) {
  return ref.read(firebaseServiceProvider).authStateChanges();
});

/// Changes whenever a different account signs in, so auth-scoped streams
/// below are rebuilt instead of leaking the previous user's data.
final currentUidProvider = Provider<String?>((ref) {
  return ref.watch(authStateProvider).valueOrNull?.uid;
});

/// True while the auth screen is signing in / registering. Keeps that screen
/// mounted so a failed sign-up (which signs the new user out again) can still
/// show its error instead of flashing other screens.
final authBusyProvider = StateProvider<bool>((ref) => false);

final currentAppUserProvider = StreamProvider<AppUser?>((ref) {
  ref.watch(currentUidProvider);
  return ref.read(firebaseServiceProvider).watchCurrentAppUser();
});

// ── Settings ──
class SettingsController extends StateNotifier<AppRuntimeSettings> {
  SettingsController(this._hive) : super(_hive.getSettings());

  final HiveService _hive;

  Future<void> update(AppRuntimeSettings Function(AppRuntimeSettings current) change) async {
    state = change(state);
    await _hive.saveSettings(state);
  }
}

final settingsProvider = StateNotifierProvider<SettingsController, AppRuntimeSettings>((ref) {
  return SettingsController(ref.read(hiveServiceProvider));
});

// ── Demo-mode role (Firebase mode takes the role from the account) ──
class AppRoleController extends StateNotifier<AppUserRole> {
  AppRoleController(this._hive) : super(_hive.getRole());

  final HiveService _hive;

  Future<void> setRole(AppUserRole role) async {
    state = role;
    await _hive.saveRole(role);
  }
}

final appRoleProvider = StateNotifierProvider<AppRoleController, AppUserRole>((ref) {
  return AppRoleController(ref.read(hiveServiceProvider));
});

// ── Classes (stored on the teacher's device) ──
class ClassRoomsController extends StateNotifier<List<ClassRoom>> {
  ClassRoomsController(this._hive) : super(_hive.getClassRooms());

  final HiveService _hive;

  Future<void> upsert(ClassRoom classRoom) async {
    final index = state.indexWhere((c) => c.id == classRoom.id);
    final next = [...state];
    if (index >= 0) {
      next[index] = classRoom;
    } else {
      next.add(classRoom);
    }
    state = next;
    await _hive.saveClassRooms(state);
  }

  Future<void> remove(String id) async {
    state = state.where((c) => c.id != id).toList(growable: false);
    await _hive.saveClassRooms(state);
  }
}

final classRoomsProvider = StateNotifierProvider<ClassRoomsController, List<ClassRoom>>((ref) {
  return ClassRoomsController(ref.read(hiveServiceProvider));
});

// ── Attendance history (local, live-updating) ──
final attendanceHistoryProvider = StreamProvider<List<AttendanceRecord>>((ref) {
  return ref.read(attendanceRepositoryProvider).watchHistory();
});

final pendingSyncCountProvider = Provider<int>((ref) {
  final records = ref.watch(attendanceHistoryProvider).valueOrNull ?? const <AttendanceRecord>[];
  return records.where((r) => !r.synced).length;
});

// ── Roster ──
final rosterProvider = StreamProvider.autoDispose<List<TenantStudent>>((ref) {
  ref.watch(currentUidProvider);
  final firebase = ref.read(firebaseServiceProvider);
  if (!firebase.isEnabled) {
    final local = ref.read(hiveServiceProvider).getRoster();
    return Stream<List<TenantStudent>>.value(<TenantStudent>[
      for (final entry in local.entries) TenantStudent(rollNumber: entry.key, name: entry.value),
    ]..sort((a, b) => a.rollNumber.compareTo(b.rollNumber)));
  }
  return firebase.watchRoster();
});

// ── Admin ──
final tenantUsersProvider = StreamProvider.autoDispose<List<AppUser>>((ref) {
  ref.watch(currentUidProvider);
  return ref.read(firebaseServiceProvider).watchTenantUsers();
});

// ── Live sessions & student status ──
final openSessionsProvider = StreamProvider.autoDispose<List<ActiveAttendanceSession>>((ref) {
  ref.watch(currentUidProvider);
  final firebase = ref.read(firebaseServiceProvider);
  if (!firebase.isEnabled) {
    return Stream<List<ActiveAttendanceSession>>.value(const <ActiveAttendanceSession>[]);
  }
  return firebase.watchOpenSessions();
});

final studentStatusProvider = StreamProvider.autoDispose.family<StudentAttendanceStatus?, String>((ref, roll) {
  ref.watch(currentUidProvider);
  final firebase = ref.read(firebaseServiceProvider);
  if (!firebase.isEnabled) {
    return Stream<StudentAttendanceStatus?>.value(null);
  }
  return firebase.watchStudentStatus(roll);
});

/// Cloud timeline with a Hive copy so history opens instantly and offline.
final studentTimelineProvider =
    StreamProvider.autoDispose.family<List<StudentAttendanceStatus>, String>((ref, roll) async* {
  ref.watch(currentUidProvider);
  final hive = ref.read(hiveServiceProvider);
  final firebase = ref.read(firebaseServiceProvider);
  yield hive.getStudentTimeline(roll);
  if (!firebase.isEnabled) {
    return;
  }
  await for (final items in firebase.watchStudentTimeline(roll)) {
    unawaited(hive.saveStudentTimeline(roll, items));
    yield items;
  }
});

// ── Student identity on this device ──
final studentProfileProvider = StateProvider<StudentProfile?>((ref) {
  return ref.read(hiveServiceProvider).getStudentProfile();
});

// ── Bluetooth ──
final bleStatusProvider = StreamProvider<BleStatus>((ref) async* {
  final ble = ref.read(bleServiceProvider);
  yield await ble.refreshStatus();
  yield* ble.statusStream;
});
