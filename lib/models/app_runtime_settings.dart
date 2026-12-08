/// Plain-language detection range instead of raw RSSI numbers.
enum DetectionRange { near, room, hall }

extension DetectionRangeX on DetectionRange {
  /// Weakest signal accepted, in dBm. Rough real-world distances with a
  /// phone advertising at high power: near ≈ 3 m, room ≈ 12 m, hall ≈ 30 m.
  int get minRssi {
    switch (this) {
      case DetectionRange.near:
        return -70;
      case DetectionRange.room:
        return -85;
      case DetectionRange.hall:
        return -98;
    }
  }

  static DetectionRange fromName(String? value) {
    return DetectionRange.values.firstWhere(
      (e) => e.name == value,
      orElse: () => DetectionRange.room,
    );
  }
}

class AppRuntimeSettings {
  const AppRuntimeSettings({
    this.range = DetectionRange.room,
    this.duplicateWindowMinutes = 20,
    this.autoCheckIn = true,
    this.localeCode = '',
    this.requireClassCode = true,
  });

  /// Teacher: how far away a student may be and still be detected.
  final DetectionRange range;

  /// Teacher: warn before taking attendance twice for the same class.
  /// `0` disables the warning.
  final int duplicateWindowMinutes;

  /// Student: start checking in when attendance opens while the app is open.
  final bool autoCheckIn;

  /// Empty string follows the system language.
  final String localeCode;

  /// Teacher: students must type the rotating code shown on screen. Stops
  /// proxy check-ins from phones that are merely in Bluetooth range.
  final bool requireClassCode;

  static const List<int> duplicateWindowOptions = <int>[0, 10, 20, 45, 90];

  int get minRssi => range.minRssi;

  AppRuntimeSettings copyWith({
    DetectionRange? range,
    int? duplicateWindowMinutes,
    bool? autoCheckIn,
    String? localeCode,
    bool? requireClassCode,
  }) {
    return AppRuntimeSettings(
      range: range ?? this.range,
      duplicateWindowMinutes: duplicateWindowMinutes ?? this.duplicateWindowMinutes,
      autoCheckIn: autoCheckIn ?? this.autoCheckIn,
      localeCode: localeCode ?? this.localeCode,
      requireClassCode: requireClassCode ?? this.requireClassCode,
    );
  }

  Map<String, dynamic> toJson() {
    return <String, dynamic>{
      'range': range.name,
      'duplicateWindowMinutes': duplicateWindowMinutes,
      'autoCheckIn': autoCheckIn,
      'localeCode': localeCode,
      'requireClassCode': requireClassCode,
    };
  }

  factory AppRuntimeSettings.fromJson(Map<dynamic, dynamic>? json) {
    if (json == null) {
      return const AppRuntimeSettings();
    }
    return AppRuntimeSettings(
      range: DetectionRangeX.fromName(json['range']?.toString()),
      duplicateWindowMinutes: (json['duplicateWindowMinutes'] as num?)?.toInt() ?? 20,
      autoCheckIn: json['autoCheckIn'] != false,
      localeCode: (json['localeCode'] ?? '').toString(),
      requireClassCode: json['requireClassCode'] != false,
    );
  }
}
