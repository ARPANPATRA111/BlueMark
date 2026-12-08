import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// BlueMark BLE protocol v2 — rotating ephemeral IDs carried in a 128-bit
/// service UUID.
///
/// ```text
/// studentKey   = HMAC-SHA256(tenantKey,  "BM2/student/" + ROLL)
/// slot         = floor(unixMillis / 30 000)
/// EID          = HMAC-SHA256(studentKey, "BM2/eid/" + uint32_be(slot) [+ classCode])[0..13]
/// service UUID = B1 4D 02 ‖ EID
/// ```
///
/// **Class code (anti-proxy).** When a teacher requires it, their screen
/// shows a 4-digit code that changes every 30 s
/// (`HMAC(sessionSecret, "BM2/code/" + uint32_be(slot)) mod 10000`). The
/// student types it and it is mixed into every token, so a phone only counts
/// if someone in the room can see the teacher's screen right now; Bluetooth
/// range alone (a phone left in a bag, a relayed signal) is not enough.
///
/// * The packet carries nothing that identifies the student without the key.
/// * The token changes every [slotSeconds], so a recording is useless shortly
///   after it is made.
/// * Students only hold their own `studentKey`; the tenant key stays on staff
///   devices, so a student cannot compute a token for someone else.
///
/// The exact same derivation is implemented natively in
/// `android/.../BlueMarkToken.kt` and `ios/Runner/AppDelegate.swift`, which
/// rotate the token while the Flutter engine may be paused. Test vectors in
/// `test/services/ble_protocol_test.dart` keep the three in lock-step.
class BleProtocol {
  const BleProtocol._();

  /// First three bytes of every BlueMark token: `0xB1 0x4D` ("BM") + version.
  static const List<int> magic = <int>[0xB1, 0x4D, 0x02];
  static const int tokenLength = 16;
  static const int eidLength = tokenLength - 3;
  static const int slotSeconds = 30;

  /// Slots on either side of "now" that are still accepted. Absorbs normal
  /// clock drift between phones while keeping the replay window ~90 s.
  static const int slotTolerance = 1;

  /// Key used only when the app runs without Firebase (demo / offline
  /// evaluation). It is public, so the UI labels this mode as not secure.
  static final Uint8List demoTenantKey =
      Uint8List.fromList(utf8.encode('bluemark-demo-key-not-secure'));

  /// A class code stays valid for this many slots after it is shown (≈ 90 s
  /// to read it, type it and be heard).
  static const int codeValiditySlots = 3;
  static const int codeLength = 4;
  static final RegExp codePattern = RegExp(r'^\d{4}$');

  /// Roll numbers double as Firestore document IDs, so keep them simple.
  static final RegExp rollPattern = RegExp(r'^[A-Z0-9_-]{2,24}$');

  static String normalizeRoll(String roll) => roll.trim().toUpperCase();

  static int slotAt(DateTime time) =>
      time.millisecondsSinceEpoch ~/ (slotSeconds * 1000);

  static Uint8List deriveStudentKey(List<int> tenantKey, String roll) {
    final hmac = Hmac(sha256, tenantKey);
    final digest = hmac.convert(utf8.encode('BM2/student/${normalizeRoll(roll)}'));
    return Uint8List.fromList(digest.bytes);
  }

  static Uint8List eid(List<int> studentKey, int slot, {String? code}) {
    final message = BytesBuilder(copy: false)
      ..add(utf8.encode('BM2/eid/'))
      ..add(_uint32BigEndian(slot));
    if (code != null && code.isNotEmpty) {
      message.add(utf8.encode(code));
    }
    final digest = Hmac(sha256, studentKey).convert(message.takeBytes());
    return Uint8List.fromList(digest.bytes.sublist(0, eidLength));
  }

  static Uint8List token(List<int> studentKey, int slot, {String? code}) {
    return Uint8List.fromList(<int>[...magic, ...eid(studentKey, slot, code: code)]);
  }

  /// The 4-digit class code shown on the teacher's screen during [slot].
  static String sessionCode(List<int> sessionSecret, int slot) {
    final message = BytesBuilder(copy: false)
      ..add(utf8.encode('BM2/code/'))
      ..add(_uint32BigEndian(slot));
    final bytes = Hmac(sha256, sessionSecret).convert(message.takeBytes()).bytes;
    final value = ((bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3]) & 0xFFFFFFFF;
    return (value % 10000).toString().padLeft(codeLength, '0');
  }

  /// Codes a student may have typed in the last [codeValiditySlots] slots.
  static List<String> validSessionCodes(List<int> sessionSecret, DateTime now) {
    final slot = slotAt(now);
    return <String>[
      for (var i = 0; i < codeValiditySlots; i++) sessionCode(sessionSecret, slot - i),
    ];
  }

  static bool hasMagic(List<int> bytes) {
    return bytes.length == tokenLength &&
        bytes[0] == magic[0] &&
        bytes[1] == magic[1] &&
        bytes[2] == magic[2];
  }

  /// Canonical, upper-case 8-4-4-4-12 representation.
  static String uuidString(List<int> bytes) {
    assert(bytes.length == tokenLength);
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  static Uint8List? bytesFromUuid(String uuid) {
    final hex = uuid.replaceAll('-', '');
    if (hex.length != tokenLength * 2) {
      return null;
    }
    final out = Uint8List(tokenLength);
    for (var i = 0; i < tokenLength; i++) {
      final value = int.tryParse(hex.substring(i * 2, i * 2 + 2), radix: 16);
      if (value == null) {
        return null;
      }
      out[i] = value;
    }
    return out;
  }

  static List<int> _uint32BigEndian(int value) {
    final v = value & 0xFFFFFFFF;
    return <int>[(v >> 24) & 0xFF, (v >> 16) & 0xFF, (v >> 8) & 0xFF, v & 0xFF];
  }

  /// Keys travel through Firestore / Hive as base64 strings.
  static String encodeKey(List<int> key) => base64Encode(key);

  static Uint8List? decodeKey(String? value) {
    if (value == null || value.isEmpty) {
      return null;
    }
    try {
      final bytes = base64Decode(value);
      return bytes.length >= 16 ? bytes : null;
    } on FormatException {
      return null;
    }
  }
}

/// Resolves observed tokens back to roll numbers for the teacher device.
///
/// Builds an `EID → roll` table for the slots around "now" and rebuilds it
/// lazily when the slot advances. With 600 students that is ~1 800 HMACs per
/// 30 s, which is negligible.
class EidResolver {
  EidResolver(Map<String, Uint8List> studentKeysByRoll)
      : _keys = Map<String, Uint8List>.unmodifiable(studentKeysByRoll);

  factory EidResolver.fromTenantKey(List<int> tenantKey, Iterable<String> rolls) {
    final keys = <String, Uint8List>{};
    for (final roll in rolls) {
      final normalized = BleProtocol.normalizeRoll(roll);
      if (normalized.isNotEmpty) {
        keys[normalized] = BleProtocol.deriveStudentKey(tenantKey, normalized);
      }
    }
    return EidResolver(keys);
  }

  final Map<String, Uint8List> _keys;
  final Map<String, String> _table = <String, String>{};
  int? _tableCenterSlot;

  int get rosterSize => _keys.length;

  /// Returns the roll number for a valid, current token, or `null`.
  ///
  /// With [codes], only tokens bound to one of those class codes are accepted;
  /// without, only code-less tokens are.
  String? resolve(List<int> token, {DateTime? now, List<String>? codes}) {
    if (!BleProtocol.hasMagic(token)) {
      return null;
    }
    _ensureTable(BleProtocol.slotAt(now ?? DateTime.now()), codes ?? const <String>[]);
    return _table[_eidKey(token, 3)];
  }

  String _tableCodes = '';

  void _ensureTable(int centerSlot, List<String> codes) {
    final codeKey = codes.join(',');
    if (_tableCenterSlot == centerSlot && _tableCodes == codeKey) {
      return;
    }
    _table.clear();
    final variants = codes.isEmpty ? const <String?>[null] : codes;
    for (final entry in _keys.entries) {
      for (var d = -BleProtocol.slotTolerance; d <= BleProtocol.slotTolerance; d++) {
        for (final code in variants) {
          final eid = BleProtocol.eid(entry.value, centerSlot + d, code: code);
          _table[_eidKey(eid, 0)] = entry.key;
        }
      }
    }
    _tableCenterSlot = centerSlot;
    _tableCodes = codeKey;
  }

  static String _eidKey(List<int> bytes, int offset) {
    final buffer = StringBuffer();
    for (var i = offset; i < offset + BleProtocol.eidLength; i++) {
      buffer.write(bytes[i].toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }
}
