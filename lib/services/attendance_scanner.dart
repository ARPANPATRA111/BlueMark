import '../core/constants/app_constants.dart';
import 'ble_protocol.dart';
import 'ble_service.dart';

class DetectedStudent {
  DetectedStudent({
    required this.rollNumber,
    required this.firstSeen,
    required this.lastSeen,
    required this.bestRssi,
  });

  final String rollNumber;
  final DateTime firstSeen;
  DateTime lastSeen;
  int bestRssi;
}

/// Turns raw scan batches into a verified attendance list for one session.
///
/// * **Sticky:** once a student is verified they stay present even if their
///   phone later sleeps or walks out of range. Presence is what we record;
///   "nearby" is just a live hint for the teacher.
/// * **Verified only:** tokens that don't resolve against the roster are
///   never added; they are only counted so the teacher can help.
class AttendanceScanner {
  AttendanceScanner({
    required EidResolver resolver,
    required this.minRssi,
    List<String> Function(DateTime now)? validCodes,
    DateTime Function()? clock,
  })  : _resolver = resolver,
        _validCodes = validCodes,
        _clock = clock ?? DateTime.now;

  EidResolver _resolver;

  /// Swaps in a fresher roster (e.g. a student signed up mid-class) without
  /// losing anyone already detected.
  set resolver(EidResolver value) => _resolver = value;
  final DateTime Function() _clock;

  /// When set, only tokens bound to one of these class codes count.
  final List<String> Function(DateTime now)? _validCodes;
  int minRssi;

  final Map<String, DetectedStudent> _detected = <String, DetectedStudent>{};
  final Map<String, DateTime> _unrecognized = <String, DateTime>{};
  DateTime? lastSignalAt;

  int get rosterSize => _resolver.rosterSize;

  /// Students in the order they were first heard.
  List<DetectedStudent> get detected {
    final list = _detected.values.toList(growable: false)
      ..sort((a, b) => a.firstSeen.compareTo(b.firstSeen));
    return list;
  }

  bool contains(String roll) => _detected.containsKey(roll);

  bool isNearby(DetectedStudent student) =>
      _clock().difference(student.lastSeen) <= AppConstants.nearbyWindow;

  /// Distinct unrecognised BlueMark tokens heard recently (≈ phones).
  int get unrecognizedCount {
    final cutoff = _clock().subtract(AppConstants.unverifiedWindow);
    _unrecognized.removeWhere((_, seen) => seen.isBefore(cutoff));
    return _unrecognized.length;
  }

  /// Returns `true` when a new student was added.
  bool ingest(ScanBatch batch) {
    final now = _clock();
    final codes = _validCodes?.call(now);
    var added = false;
    for (var i = 0; i < batch.tokens.length; i++) {
      final rssi = batch.rssi[i];
      if (rssi < minRssi) {
        continue;
      }
      final token = batch.tokens[i];
      lastSignalAt = now;

      final roll = _resolver.resolve(token, now: now, codes: codes);
      if (roll == null) {
        if (BleProtocol.hasMagic(token)) {
          _unrecognized[BleProtocol.uuidString(token)] = now;
        }
        continue;
      }

      final existing = _detected[roll];
      if (existing != null) {
        existing.lastSeen = now;
        if (rssi > existing.bestRssi) {
          existing.bestRssi = rssi;
        }
        continue;
      }
      if (_detected.length >= AppConstants.maxTrackedStudents) {
        continue;
      }
      _detected[roll] = DetectedStudent(rollNumber: roll, firstSeen: now, lastSeen: now, bestRssi: rssi);
      added = true;
    }
    return added;
  }
}
