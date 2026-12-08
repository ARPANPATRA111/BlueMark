class AppConstants {
  const AppConstants._();

  static const String appName = 'BlueMark';

  // ── Student check-in (battery budget) ──
  /// Longest a single check-in broadcast runs. It stops sooner as soon as
  /// the teacher's save is seen.
  static const Duration checkInDuration = Duration(minutes: 3);

  // ── Teacher scan ──
  /// Scanning auto-pauses after this long to protect the teacher's battery.
  static const Duration maxScanDuration = Duration(minutes: 10);

  /// A detected student shows as "nearby" if heard within this window.
  static const Duration nearbyWindow = Duration(seconds: 20);

  /// Unrecognised tokens are counted over this window (≈ one rotation).
  static const Duration unverifiedWindow = Duration(seconds: 15);

  /// How often the teacher publishes "I can see you" markers to students.
  static const Duration seenPublishInterval = Duration(seconds: 4);

  /// If a student broadcasting with a class code isn't seen by then, they are
  /// prompted to check the code.
  static const Duration notSeenHintAfter = Duration(seconds: 45);

  /// Hard cap on tracked students to bound memory in very dense halls.
  static const int maxTrackedStudents = 1000;

  // ── Sync ──
  static const int firestoreBatchSize = 400;
  static const Duration syncTimeout = Duration(seconds: 20);
  static const int rosterLimit = 2000;

  // ── Firestore collections ──
  static const String usersCollection = 'users';
  static const String tenantsCollection = 'tenants';
  static const String attendanceCollection = 'attendance';
  static const String attendanceReceiptCollection = 'attendance_receipts';
  static const String studentCollection = 'students';
  static const String activeSessionCollection = 'active_sessions';
  static const String secureCollection = 'secure';
  static const String bleKeyDoc = 'ble';
  static const String bleKeysCollection = 'ble_keys';
  static const String seenCollection = 'seen';

  /// Institution codes double as Firestore document ids.
  static final RegExp tenantCodePattern = RegExp(r'^[A-Z0-9_-]{3,30}$');
}
