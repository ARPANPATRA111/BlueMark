import '../core/utils/date_parsing.dart';

/// The student's identity on this device.
///
/// In Firebase mode it is derived from the signed-in account (no second
/// registration form); in demo mode the student types it once.
class StudentProfile {
  const StudentProfile({
    required this.rollNumber,
    required this.name,
    required this.createdAt,
  });

  final String rollNumber;
  final String name;
  final DateTime createdAt;

  StudentProfile copyWith({String? rollNumber, String? name}) {
    return StudentProfile(
      rollNumber: rollNumber ?? this.rollNumber,
      name: name ?? this.name,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'rollNumber': rollNumber,
      'name': name,
      'createdAt': utcIso(createdAt),
    };
  }

  factory StudentProfile.fromJson(Map<dynamic, dynamic> json) {
    return StudentProfile(
      rollNumber: (json['rollNumber'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      createdAt: parseDate(json['createdAt'], fallback: DateTime.now()),
    );
  }
}
