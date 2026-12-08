import 'dart:math';

class ClassRoom {
  const ClassRoom({
    required this.id,
    required this.subject,
    required this.section,
  });

  /// New classes get a random id so two teachers' "Maths" never collide.
  factory ClassRoom.create({required String subject, String section = ''}) {
    final random = Random.secure();
    final suffix = List<String>.generate(8, (_) => random.nextInt(36).toRadixString(36)).join();
    return ClassRoom(
      id: 'c_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}$suffix',
      subject: subject.trim(),
      section: section.trim(),
    );
  }

  final String id;
  final String subject;
  final String section;

  String get label => section.isEmpty ? subject : '$subject · $section';

  /// Up to two letters for the class icon (works for any script).
  String get initials {
    final words = subject.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    if (words.isEmpty) {
      return '?';
    }
    if (words.length == 1) {
      return String.fromCharCodes(words.first.runes.take(2)).toUpperCase();
    }
    return (String.fromCharCode(words[0].runes.first) + String.fromCharCode(words[1].runes.first))
        .toUpperCase();
  }

  ClassRoom copyWith({String? subject, String? section}) {
    return ClassRoom(
      id: id,
      subject: subject ?? this.subject,
      section: section ?? this.section,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'id': id,
      'subject': subject,
      'section': section,
    };
  }

  factory ClassRoom.fromJson(Map<dynamic, dynamic> json) {
    return ClassRoom(
      id: (json['id'] ?? '').toString(),
      subject: (json['subject'] ?? '').toString(),
      section: (json['section'] ?? '').toString(),
    );
  }
}
