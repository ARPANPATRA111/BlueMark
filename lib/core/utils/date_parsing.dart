/// Parses dates from Firestore `Timestamp`s, `DateTime`s and ISO-8601
/// strings. Returns `null` when the value can't be understood.
DateTime? parseDateOrNull(Object? raw) {
  if (raw == null) {
    return null;
  }
  if (raw is DateTime) {
    return raw;
  }
  if (raw is String) {
    return DateTime.tryParse(raw);
  }
  if (raw is int) {
    return DateTime.fromMillisecondsSinceEpoch(raw);
  }
  try {
    // cloud_firestore Timestamp, without importing the plugin into models.
    final converted = (raw as dynamic).toDate();
    if (converted is DateTime) {
      return converted;
    }
  } catch (_) {
    // Not a Timestamp-like object.
  }
  return DateTime.tryParse(raw.toString());
}

DateTime parseDate(Object? raw, {DateTime? fallback}) {
  return parseDateOrNull(raw) ?? fallback ?? DateTime.fromMillisecondsSinceEpoch(0);
}

/// Timestamps are written in UTC (`…Z`) so ordering and display are correct
/// across time zones. Readers call `.toLocal()` for display.
String utcIso(DateTime value) => value.toUtc().toIso8601String();
