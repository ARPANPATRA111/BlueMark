import '../core/utils/date_parsing.dart';

/// One entry in the institution roster (`tenants/{t}/students/{roll}`).
class TenantStudent {
  const TenantStudent({
    required this.rollNumber,
    required this.name,
    this.section = '',
    this.linkedUserId,
    this.bleKeyVersion = 0,
    this.updatedAt,
  });

  final String rollNumber;
  final String name;
  final String section;

  /// Firebase uid of the student account that claimed this roll number.
  final String? linkedUserId;

  /// Version of the tenant key this student's BLE key was provisioned with.
  /// `0` means not provisioned yet.
  final int bleKeyVersion;
  final DateTime? updatedAt;

  bool get isLinked => linkedUserId != null && linkedUserId!.isNotEmpty;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'rollNumber': rollNumber,
      'name': name,
      'section': section,
      'linkedUserId': linkedUserId,
      'bleKeyVersion': bleKeyVersion,
      if (updatedAt != null) 'updatedAt': utcIso(updatedAt!),
    };
  }

  factory TenantStudent.fromJson(Map<dynamic, dynamic> json) {
    final linked = json['linkedUserId']?.toString();
    return TenantStudent(
      rollNumber: (json['rollNumber'] ?? '').toString().toUpperCase(),
      name: (json['name'] ?? '').toString(),
      section: (json['section'] ?? '').toString(),
      linkedUserId: (linked == null || linked.isEmpty) ? null : linked,
      bleKeyVersion: (json['bleKeyVersion'] as num?)?.toInt() ?? 0,
      updatedAt: parseDateOrNull(json['updatedAt']),
    );
  }
}
