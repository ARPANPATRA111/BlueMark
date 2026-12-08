import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../core/constants/app_constants.dart';
import '../core/utils/app_logger.dart';
import '../core/utils/date_parsing.dart';
import '../models/active_attendance_session.dart';
import '../models/app_user.dart';
import '../models/app_user_role.dart';
import '../models/attendance_record.dart';
import '../models/student_attendance_status.dart';
import '../models/tenant_student.dart';
import 'ble_protocol.dart';
import 'hive_service.dart';

/// Failure with a stable [code] that the UI maps to localized copy.
class AppFailure implements Exception {
  const AppFailure(this.code, [this.detail]);

  /// `wrong-credentials`, `network`, `too-many`, `email-in-use`,
  /// `institution-not-found`, `institution-taken`, `roll-taken`,
  /// `auth-disabled`, `weak-password`, `not-configured`, `forbidden`, `unknown`.
  final String code;
  final Object? detail;

  @override
  String toString() => 'AppFailure($code${detail == null ? '' : ': $detail'})';
}

/// The signed-in user's tenant and role, cached from their profile stream so
/// Firestore calls don't re-read the user document every time.
class FirebaseContext {
  const FirebaseContext({
    required this.uid,
    required this.tenantId,
    required this.role,
    required this.displayName,
    this.rollNumber,
  });

  final String uid;
  final String tenantId;
  final AppUserRole role;
  final String displayName;
  final String? rollNumber;

  bool get isStaff => role == AppUserRole.admin || role == AppUserRole.teacher;
}

class FirebaseService {
  FirebaseService._();

  static final FirebaseService instance = FirebaseService._();

  bool _enabled = false;
  FirebaseContext? _context;

  bool get isEnabled => _enabled;

  User? get currentAuthUser => _enabled ? FirebaseAuth.instance.currentUser : null;

  String get currentUid => currentAuthUser?.uid ?? 'local_device';

  FirebaseFirestore get _db => FirebaseFirestore.instance;

  Future<void> init() async {
    if (_enabled) {
      return;
    }
    try {
      await Firebase.initializeApp();
      _enabled = true;
      AppLogger.firebase('Firebase initialized');
    } catch (error, stackTrace) {
      // No google-services.json / GoogleService-Info.plist: run in demo mode.
      AppLogger.firebaseError('Firebase not configured; running in demo mode', error, stackTrace);
      _enabled = false;
    }
  }

  // ───────────────────────── Auth ─────────────────────────

  Stream<User?> authStateChanges() {
    if (!_enabled) {
      return Stream<User?>.value(null);
    }
    return FirebaseAuth.instance.authStateChanges();
  }

  Stream<AppUser?> watchCurrentAppUser() {
    if (!_enabled) {
      return Stream<AppUser?>.value(null);
    }
    return FirebaseAuth.instance.authStateChanges().asyncExpand((authUser) {
      if (authUser == null) {
        _context = null;
        return Stream<AppUser?>.value(null);
      }
      return _userDoc(authUser.uid).snapshots().map((snapshot) {
        final data = snapshot.data();
        if (data == null) {
          _context = null;
          return null;
        }
        final user = AppUser.fromJson(data);
        _context = _contextFrom(authUser.uid, user);
        return user;
      });
    });
  }

  Future<void> signIn({required String email, required String password}) async {
    _requireEnabled();
    try {
      await FirebaseAuth.instance.signInWithEmailAndPassword(email: email.trim(), password: password);
    } on FirebaseAuthException catch (error) {
      AppLogger.firebaseError('signIn failed: ${error.code}', error);
      throw AppFailure(_authCode(error));
    }
  }

  Future<void> sendPasswordReset(String email) async {
    _requireEnabled();
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (error) {
      // Don't reveal whether the address exists.
      if (error.code == 'user-not-found' || error.code == 'invalid-email') {
        return;
      }
      throw AppFailure(_authCode(error));
    }
  }

  /// Students and teachers join an existing institution; admins create a new
  /// one. The Firestore rules enforce the same, this just gives clean errors.
  Future<void> register({
    required String email,
    required String password,
    required String displayName,
    required String tenantId,
    required AppUserRole role,
    String? rollNumber,
  }) async {
    _requireEnabled();
    assert(role == AppUserRole.student || role == AppUserRole.teacher || role == AppUserRole.admin);

    final UserCredential credential;
    try {
      credential = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      throw AppFailure(_authCode(error));
    }

    final user = credential.user!;
    final tenant = tenantId.trim().toUpperCase();
    final effectiveRole = role == AppUserRole.teacher ? AppUserRole.pendingTeacher : role;
    final roll = rollNumber == null ? null : BleProtocol.normalizeRoll(rollNumber);
    final profile = AppUser(
      uid: user.uid,
      tenantId: tenant,
      role: effectiveRole,
      displayName: displayName.trim(),
      email: email.trim().toLowerCase(),
      createdAt: DateTime.now(),
      isActive: true,
      requestedRole: role.name,
      teacherApproved: effectiveRole != AppUserRole.pendingTeacher,
      rollNumber: roll,
    );
    final userData = <String, dynamic>{
      ...profile.toJson(),
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };

    try {
      await user.updateDisplayName(displayName.trim());
      if (role == AppUserRole.admin) {
        final batch = _db.batch()
          ..set(_db.collection(AppConstants.tenantsCollection).doc(tenant), <String, dynamic>{
            'ownerUid': user.uid,
            'createdAt': FieldValue.serverTimestamp(),
          })
          ..set(_userDoc(user.uid), userData);
        await batch.commit();
      } else {
        await _userDoc(user.uid).set(userData);
      }
    } on FirebaseException catch (error) {
      await _rollbackRegistration(user, deleteProfile: false);
      if (error.code == 'permission-denied') {
        throw AppFailure(role == AppUserRole.admin ? 'institution-taken' : 'institution-not-found');
      }
      throw AppFailure(error.code == 'unavailable' ? 'network' : 'unknown', error);
    }

    _context = _contextFrom(user.uid, profile);

    if (role == AppUserRole.student && roll != null) {
      try {
        await ensureOwnRosterEntry(rollNumber: roll, name: displayName.trim());
      } on AppFailure catch (failure) {
        if (failure.code == 'roll-taken') {
          await _rollbackRegistration(user, deleteProfile: true);
        }
        rethrow;
      }
    }
  }

  Future<void> _rollbackRegistration(User user, {required bool deleteProfile}) async {
    try {
      if (deleteProfile) {
        await _userDoc(user.uid).delete();
      }
      await user.delete();
    } catch (error) {
      AppLogger.firebaseError('Registration rollback incomplete', error);
      await FirebaseAuth.instance.signOut();
    }
    _context = null;
  }

  Future<void> signOut() async {
    if (!_enabled) {
      return;
    }
    _context = null;
    await FirebaseAuth.instance.signOut();
  }

  String _authCode(FirebaseAuthException error) {
    switch (error.code) {
      case 'invalid-credential':
      case 'wrong-password':
      case 'user-not-found':
      case 'invalid-email':
      case 'user-disabled':
        return 'wrong-credentials';
      case 'network-request-failed':
        return 'network';
      case 'too-many-requests':
        return 'too-many';
      case 'email-already-in-use':
        return 'email-in-use';
      case 'operation-not-allowed':
        return 'auth-disabled';
      case 'weak-password':
        return 'weak-password';
      default:
        return 'unknown';
    }
  }

  void _requireEnabled() {
    if (!_enabled) {
      throw const AppFailure('not-configured');
    }
  }

  // ───────────────────────── Context ─────────────────────────

  FirebaseContext _contextFrom(String uid, AppUser user) {
    return FirebaseContext(
      uid: uid,
      tenantId: user.tenantId,
      role: user.role,
      displayName: user.displayName.isEmpty ? user.email : user.displayName,
      rollNumber: user.rollNumber,
    );
  }

  /// Current user's context; reads the profile only when not cached yet.
  Future<FirebaseContext?> context() async {
    if (!_enabled) {
      return null;
    }
    final authUser = FirebaseAuth.instance.currentUser;
    if (authUser == null) {
      _context = null;
      return null;
    }
    final cached = _context;
    if (cached != null && cached.uid == authUser.uid) {
      return cached;
    }
    final snapshot = await _userDoc(authUser.uid).get();
    final data = snapshot.data();
    if (data == null) {
      return null;
    }
    final user = AppUser.fromJson(data);
    if (user.tenantId.isEmpty) {
      return null;
    }
    return _context = _contextFrom(authUser.uid, user);
  }

  Future<FirebaseContext> _requireStaff() async {
    final ctx = await context();
    if (ctx == null || !ctx.isStaff) {
      throw const AppFailure('forbidden');
    }
    return ctx;
  }

  Future<FirebaseContext> _requireAdmin() async {
    final ctx = await context();
    if (ctx == null || ctx.role != AppUserRole.admin) {
      throw const AppFailure('forbidden');
    }
    return ctx;
  }

  // ───────────────────────── Roster ─────────────────────────

  Future<List<TenantStudent>> fetchRoster() async {
    final ctx = await _requireStaff();
    final snapshot = await _tenant(ctx.tenantId, AppConstants.studentCollection)
        .limit(AppConstants.rosterLimit)
        .get();
    return snapshot.docs
        .map((doc) => TenantStudent.fromJson(<String, dynamic>{'rollNumber': doc.id, ...doc.data()}))
        .where((s) => s.rollNumber.isNotEmpty)
        .toList(growable: false);
  }

  Stream<List<TenantStudent>> watchRoster() async* {
    final ctx = await context();
    if (ctx == null || !ctx.isStaff) {
      yield const <TenantStudent>[];
      return;
    }
    yield* _tenant(ctx.tenantId, AppConstants.studentCollection)
        .orderBy('rollNumber')
        .limit(AppConstants.rosterLimit)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => TenantStudent.fromJson(<String, dynamic>{'rollNumber': doc.id, ...doc.data()}))
            .toList(growable: false));
  }

  Future<void> upsertRosterStudent({required String rollNumber, required String name, String section = ''}) async {
    final ctx = await _requireStaff();
    final roll = BleProtocol.normalizeRoll(rollNumber);
    await _tenant(ctx.tenantId, AppConstants.studentCollection).doc(roll).set(<String, dynamic>{
      'rollNumber': roll,
      'name': name.trim(),
      'section': section.trim(),
      'tenantId': ctx.tenantId,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Links the signed-in student to their roster entry, creating it if needed.
  ///
  /// A single merge write with no read: the rules only let a student read a
  /// roster entry once it is linked to *their* account, and refuse the write
  /// if the roll number is already linked to someone else.
  Future<void> ensureOwnRosterEntry({required String rollNumber, required String name}) async {
    final ctx = await context();
    if (ctx == null || ctx.role != AppUserRole.student) {
      return;
    }
    final roll = BleProtocol.normalizeRoll(rollNumber);
    try {
      await _tenant(ctx.tenantId, AppConstants.studentCollection).doc(roll).set(<String, dynamic>{
        'rollNumber': roll,
        'name': name,
        'linkedUserId': ctx.uid,
        'tenantId': ctx.tenantId,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } on FirebaseException catch (error) {
      if (error.code == 'permission-denied') {
        throw const AppFailure('roll-taken');
      }
      rethrow;
    }
  }

  // ───────────────────────── BLE keys ─────────────────────────

  DocumentReference<Map<String, dynamic>> _tenantKeyRef(String tenantId) => _db
      .collection(AppConstants.tenantsCollection)
      .doc(tenantId)
      .collection(AppConstants.secureCollection)
      .doc(AppConstants.bleKeyDoc);

  CachedKey? _parseKey(Map<String, dynamic>? data) {
    final key = BleProtocol.decodeKey(data?['key']?.toString());
    if (key == null) {
      return null;
    }
    return CachedKey(key: key, version: (data!['version'] as num?)?.toInt() ?? 1);
  }

  static Uint8List _randomKey() {
    final random = Random.secure();
    return Uint8List.fromList(List<int>.generate(32, (_) => random.nextInt(256)));
  }

  /// Staff only. Returns the institution key, creating it on first use.
  Future<CachedKey> ensureTenantKey() async {
    final ctx = await _requireStaff();
    final ref = _tenantKeyRef(ctx.tenantId);
    final existing = _parseKey((await ref.get()).data());
    if (existing != null) {
      return existing;
    }
    return _db.runTransaction<CachedKey>((tx) async {
      final snapshot = await tx.get(ref);
      final current = _parseKey(snapshot.data());
      if (current != null) {
        return current;
      }
      final key = _randomKey();
      tx.set(ref, <String, dynamic>{
        'key': BleProtocol.encodeKey(key),
        'version': 1,
        'createdBy': ctx.uid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return CachedKey(key: key, version: 1);
    });
  }

  /// Admin only. Invalidates every student key; staff devices re-provision
  /// students on their next sync.
  Future<CachedKey> rotateTenantKey() async {
    final ctx = await _requireAdmin();
    final ref = _tenantKeyRef(ctx.tenantId);
    return _db.runTransaction<CachedKey>((tx) async {
      final snapshot = await tx.get(ref);
      final version = ((_parseKey(snapshot.data())?.version) ?? 0) + 1;
      final key = _randomKey();
      tx.set(ref, <String, dynamic>{
        'key': BleProtocol.encodeKey(key),
        'version': version,
        'createdBy': ctx.uid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return CachedKey(key: key, version: version);
    });
  }

  /// Writes per-student keys for roster entries that are missing or outdated.
  /// Students only ever receive their own derived key, never the tenant key.
  Future<int> provisionStudentKeys(List<TenantStudent> roster, CachedKey tenantKey) async {
    final ctx = await _requireStaff();
    final stale = roster.where((s) => s.bleKeyVersion != tenantKey.version).toList(growable: false);
    if (stale.isEmpty) {
      return 0;
    }

    var batch = _db.batch();
    var writes = 0;
    for (final student in stale) {
      final roll = BleProtocol.normalizeRoll(student.rollNumber);
      final studentKey = BleProtocol.deriveStudentKey(tenantKey.key, roll);
      batch.set(_tenant(ctx.tenantId, AppConstants.bleKeysCollection).doc(roll), <String, dynamic>{
        'key': BleProtocol.encodeKey(studentKey),
        'version': tenantKey.version,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      batch.set(
        _tenant(ctx.tenantId, AppConstants.studentCollection).doc(roll),
        <String, dynamic>{'bleKeyVersion': tenantKey.version},
        SetOptions(merge: true),
      );
      writes += 2;
      if (writes >= AppConstants.firestoreBatchSize) {
        await batch.commit();
        batch = _db.batch();
        writes = 0;
      }
    }
    if (writes > 0) {
      await batch.commit();
    }
    AppLogger.firebase('Provisioned ${stale.length} student key(s) (v${tenantKey.version})');
    return stale.length;
  }

  Stream<CachedKey?> watchOwnStudentKey(String rollNumber) async* {
    final ctx = await context();
    if (ctx == null) {
      yield null;
      return;
    }
    final roll = BleProtocol.normalizeRoll(rollNumber);
    yield* _tenant(ctx.tenantId, AppConstants.bleKeysCollection)
        .doc(roll)
        .snapshots()
        .map((snapshot) => _parseKey(snapshot.data()));
  }

  // ───────────────────────── Sessions ─────────────────────────

  Future<void> openSession({
    required String sessionId,
    required String classId,
    required String classLabel,
    required DateTime startedAt,
    bool requiresCode = false,
  }) async {
    final ctx = await context();
    if (ctx == null || !ctx.isStaff) {
      return;
    }
    await _tenant(ctx.tenantId, AppConstants.activeSessionCollection).doc(sessionId).set(<String, dynamic>{
      'requiresCode': requiresCode,
      'id': sessionId,
      'classId': classId,
      'classLabel': classLabel,
      'teacherId': ctx.uid,
      'teacherName': ctx.displayName,
      'isActive': true,
      'startedAt': utcIso(startedAt),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> closeSession(String sessionId) async {
    final ctx = await context();
    if (ctx == null || !ctx.isStaff || sessionId.isEmpty) {
      return;
    }
    await _tenant(ctx.tenantId, AppConstants.activeSessionCollection).doc(sessionId).set(<String, dynamic>{
      'teacherId': ctx.uid,
      'isActive': false,
      'endedAt': utcIso(DateTime.now()),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Tells students "your teacher can see you" so their phones stop
  /// broadcasting right away instead of waiting for the teacher to save.
  Future<void> markSeen(String sessionId, Iterable<String> rolls) async {
    final ctx = await context();
    if (ctx == null || !ctx.isStaff || sessionId.isEmpty) {
      return;
    }
    final batch = _db.batch();
    final seen = _tenant(ctx.tenantId, AppConstants.activeSessionCollection)
        .doc(sessionId)
        .collection(AppConstants.seenCollection);
    var count = 0;
    for (final roll in rolls) {
      batch.set(seen.doc(BleProtocol.normalizeRoll(roll)), <String, dynamic>{
        'seenAt': FieldValue.serverTimestamp(),
        'teacherId': ctx.uid,
      });
      if (++count >= AppConstants.firestoreBatchSize) {
        break;
      }
    }
    if (count > 0) {
      await batch.commit();
    }
  }

  Stream<bool> watchSeen(String sessionId, String rollNumber) async* {
    final ctx = await context();
    if (ctx == null) {
      yield false;
      return;
    }
    yield* _tenant(ctx.tenantId, AppConstants.activeSessionCollection)
        .doc(sessionId)
        .collection(AppConstants.seenCollection)
        .doc(BleProtocol.normalizeRoll(rollNumber))
        .snapshots()
        .map((snapshot) => snapshot.exists);
  }

  Stream<List<ActiveAttendanceSession>> watchOpenSessions() async* {
    final ctx = await context();
    if (ctx == null) {
      yield const <ActiveAttendanceSession>[];
      return;
    }
    yield* _tenant(ctx.tenantId, AppConstants.activeSessionCollection)
        .where('isActive', isEqualTo: true)
        .orderBy('startedAt', descending: true)
        .limit(10)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => ActiveAttendanceSession.fromJson(doc.data()))
            .toList(growable: false));
  }

  // ───────────────────────── Attendance ─────────────────────────

  /// Uploads a record, publishes per-student receipts and closes the session.
  /// Idempotent: safe to retry after a timeout.
  Future<String?> syncAttendanceRecord(AttendanceRecord record) async {
    final ctx = await context();
    if (ctx == null || !ctx.isStaff) {
      return null;
    }

    final docRef = _tenant(ctx.tenantId, AppConstants.attendanceCollection)
        .doc(record.cloudDocId?.isNotEmpty == true ? record.cloudDocId : record.id);
    final markedAt = utcIso(record.createdAt);

    await docRef.set(<String, dynamic>{
      'id': record.id,
      'tenantId': ctx.tenantId,
      'sessionId': record.sessionId,
      'classId': record.classId,
      'classLabel': record.classLabel,
      'teacherId': ctx.uid,
      'teacherName': ctx.displayName,
      'createdAt': markedAt,
      'presentCount': record.presentCount,
      'students': record.students.map((e) => e.toJson()).toList(growable: false),
      'auditLogs': record.auditLogs.map((e) => e.toJson()).toList(growable: false),
      'syncedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    var batch = _db.batch();
    var writes = 0;
    for (final student in record.students) {
      final roll = BleProtocol.normalizeRoll(student.rollNumber);
      batch.set(
        _tenant(ctx.tenantId, AppConstants.attendanceReceiptCollection).doc('${record.id}_$roll'),
        <String, dynamic>{
          'id': '${record.id}_$roll',
          'tenantId': ctx.tenantId,
          'attendanceId': record.id,
          'sessionId': record.sessionId,
          'rollNumber': roll,
          'studentName': student.name,
          'classId': record.classId,
          'classLabel': record.classLabel,
          'teacherId': ctx.uid,
          'teacherName': ctx.displayName,
          'status': 'present',
          'markedAt': markedAt,
          'syncedAt': FieldValue.serverTimestamp(),
        },
      );
      batch.set(
        _tenant(ctx.tenantId, AppConstants.studentCollection).doc(roll),
        <String, dynamic>{
          'rollNumber': roll,
          'lastAttendanceStatus': 'present',
          'lastAttendanceRecordId': record.id,
          'lastAttendanceSessionId': record.sessionId,
          'lastAttendanceClassId': record.classId,
          'lastAttendanceClassLabel': record.classLabel,
          'lastAttendanceTeacherId': ctx.uid,
          'lastAttendanceTeacherName': ctx.displayName,
          'lastAttendanceMarkedAt': markedAt,
        },
        SetOptions(merge: true),
      );
      writes += 2;
      if (writes >= AppConstants.firestoreBatchSize) {
        await batch.commit();
        batch = _db.batch();
        writes = 0;
      }
    }
    if (writes > 0) {
      await batch.commit();
    }

    await closeSession(record.sessionId);
    return docRef.id;
  }

  Stream<StudentAttendanceStatus?> watchStudentStatus(String rollNumber) async* {
    final ctx = await context();
    if (ctx == null) {
      yield null;
      return;
    }
    final roll = BleProtocol.normalizeRoll(rollNumber);
    yield* _tenant(ctx.tenantId, AppConstants.studentCollection).doc(roll).snapshots().map((snapshot) {
      final data = snapshot.data();
      final recordId = (data?['lastAttendanceRecordId'] ?? '').toString();
      final markedAt = parseDateOrNull(data?['lastAttendanceMarkedAt']);
      if (data == null || recordId.isEmpty || markedAt == null) {
        return null;
      }
      return StudentAttendanceStatus(
        rollNumber: roll,
        recordId: recordId,
        sessionId: (data['lastAttendanceSessionId'] ?? '').toString(),
        classId: (data['lastAttendanceClassId'] ?? '').toString(),
        classLabel: (data['lastAttendanceClassLabel'] ?? '').toString(),
        markedAt: markedAt,
        teacherId: (data['lastAttendanceTeacherId'] ?? '').toString(),
        teacherName: (data['lastAttendanceTeacherName'] ?? '').toString(),
        isPresent: (data['lastAttendanceStatus'] ?? '') == 'present',
      );
    });
  }

  Stream<List<StudentAttendanceStatus>> watchStudentTimeline(String rollNumber) async* {
    final ctx = await context();
    if (ctx == null) {
      yield const <StudentAttendanceStatus>[];
      return;
    }
    final roll = BleProtocol.normalizeRoll(rollNumber);
    yield* _tenant(ctx.tenantId, AppConstants.attendanceReceiptCollection)
        .where('rollNumber', isEqualTo: roll)
        .orderBy('markedAt', descending: true)
        .limit(100)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) {
              final data = doc.data();
              return StudentAttendanceStatus(
                rollNumber: roll,
                recordId: (data['attendanceId'] ?? doc.id).toString(),
                sessionId: (data['sessionId'] ?? '').toString(),
                classId: (data['classId'] ?? '').toString(),
                classLabel: (data['classLabel'] ?? '').toString(),
                markedAt: parseDate(data['markedAt'], fallback: DateTime.now()),
                teacherId: (data['teacherId'] ?? '').toString(),
                teacherName: (data['teacherName'] ?? '').toString(),
                isPresent: (data['status'] ?? 'present') == 'present',
              );
            }).toList(growable: false));
  }

  // ───────────────────────── Admin ─────────────────────────

  /// Institutions created before tenant documents existed get one now, so
  /// students and teachers can keep joining with the institution code.
  Future<void> ensureTenantDocument() async {
    final ctx = await context();
    if (ctx == null || ctx.role != AppUserRole.admin) {
      return;
    }
    final ref = _db.collection(AppConstants.tenantsCollection).doc(ctx.tenantId);
    if (!(await ref.get()).exists) {
      await ref.set(<String, dynamic>{'ownerUid': ctx.uid, 'createdAt': FieldValue.serverTimestamp()});
    }
  }

  Stream<List<AppUser>> watchTenantUsers() async* {
    final ctx = await context();
    if (ctx == null || ctx.role != AppUserRole.admin) {
      yield const <AppUser>[];
      return;
    }
    yield* _db
        .collection(AppConstants.usersCollection)
        .where('tenantId', isEqualTo: ctx.tenantId)
        .orderBy('displayName')
        .limit(500)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => AppUser.fromJson(doc.data())).toList(growable: false));
  }

  Future<void> updateUserRole({required String userId, required AppUserRole role}) async {
    await _requireAdmin();
    await _userDoc(userId).set(<String, dynamic>{
      'role': role.name,
      'teacherApproved': role == AppUserRole.teacher || role == AppUserRole.admin,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> setUserActive({required String userId, required bool isActive}) async {
    await _requireAdmin();
    await _userDoc(userId).set(<String, dynamic>{
      'isActive': isActive,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<({int students, int staff, int sessions})> fetchTenantStats() async {
    final ctx = await _requireAdmin();
    final results = await Future.wait(<Future<AggregateQuerySnapshot>>[
      _tenant(ctx.tenantId, AppConstants.studentCollection).count().get(),
      _db
          .collection(AppConstants.usersCollection)
          .where('tenantId', isEqualTo: ctx.tenantId)
          .where('role', whereIn: <String>['admin', 'teacher'])
          .count()
          .get(),
      _tenant(ctx.tenantId, AppConstants.attendanceCollection).count().get(),
    ]);
    return (
      students: results[0].count ?? 0,
      staff: results[1].count ?? 0,
      sessions: results[2].count ?? 0,
    );
  }

  // ───────────────────────── Paths ─────────────────────────

  DocumentReference<Map<String, dynamic>> _userDoc(String uid) =>
      _db.collection(AppConstants.usersCollection).doc(uid);

  CollectionReference<Map<String, dynamic>> _tenant(String tenantId, String sub) =>
      _db.collection(AppConstants.tenantsCollection).doc(tenantId).collection(sub);
}
