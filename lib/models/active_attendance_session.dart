import '../core/utils/date_parsing.dart';

class ActiveAttendanceSession {
  const ActiveAttendanceSession({
    required this.id,
    required this.classId,
    required this.classLabel,
    required this.teacherId,
    required this.teacherName,
    required this.startedAt,
    required this.isActive,
    this.requiresCode = false,
  });

  /// Sessions older than this are treated as abandoned (e.g. the teacher's
  /// phone died) so students don't see a stale "attendance is open" banner.
  static const Duration maxAge = Duration(minutes: 15);

  final String id;
  final String classId;
  final String classLabel;
  final String teacherId;
  final String teacherName;
  final DateTime startedAt;
  final bool isActive;

  /// Students must type the code shown on the teacher's screen.
  final bool requiresCode;

  bool isOpenAt(DateTime now) => isActive && now.difference(startedAt) < maxAge;

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'classId': classId,
      'classLabel': classLabel,
      'teacherId': teacherId,
      'teacherName': teacherName,
      'startedAt': utcIso(startedAt),
      'isActive': isActive,
      'requiresCode': requiresCode,
    };
  }

  factory ActiveAttendanceSession.fromJson(Map<dynamic, dynamic> json) {
    return ActiveAttendanceSession(
      id: (json['id'] ?? '').toString(),
      classId: (json['classId'] ?? '').toString(),
      classLabel: (json['classLabel'] ?? '').toString(),
      teacherId: (json['teacherId'] ?? '').toString(),
      teacherName: (json['teacherName'] ?? '').toString(),
      startedAt: parseDate(json['startedAt'], fallback: DateTime.now()),
      isActive: json['isActive'] == true,
      requiresCode: json['requiresCode'] == true,
    );
  }
}
