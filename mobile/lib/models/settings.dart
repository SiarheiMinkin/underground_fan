import 'dart:convert';

class FanSettings {
  const FanSettings({
    required this.tempTarget,
    required this.humTarget,
    required this.tempHyst,
    required this.humHyst,
    required this.deviceName,
  });

  final double tempTarget;
  final double humTarget;
  final double tempHyst;
  final double humHyst;
  final String deviceName;

  static const defaultDeviceName = 'UndergroundFan';
  static const maxDeviceNameLength = 20;

  factory FanSettings.defaults() {
    return const FanSettings(
      tempTarget: 5.0,
      humTarget: 90.0,
      tempHyst: 1.0,
      humHyst: 5.0,
      deviceName: defaultDeviceName,
    );
  }

  factory FanSettings.fromJson(Map<String, dynamic> json) {
    final rawName = (json['deviceName'] as String?)?.trim();
    return FanSettings(
      tempTarget: (json['tempTarget'] as num?)?.toDouble() ?? 5.0,
      humTarget: (json['humTarget'] as num?)?.toDouble() ?? 90.0,
      tempHyst: (json['tempHyst'] as num?)?.toDouble() ?? 1.0,
      humHyst: (json['humHyst'] as num?)?.toDouble() ?? 5.0,
      deviceName: sanitizeDeviceName(rawName),
    );
  }

  FanSettings copyWith({
    double? tempTarget,
    double? humTarget,
    double? tempHyst,
    double? humHyst,
    String? deviceName,
  }) {
    return FanSettings(
      tempTarget: tempTarget ?? this.tempTarget,
      humTarget: humTarget ?? this.humTarget,
      tempHyst: tempHyst ?? this.tempHyst,
      humHyst: humHyst ?? this.humHyst,
      deviceName: deviceName != null ? sanitizeDeviceName(deviceName) : this.deviceName,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'tempTarget': tempTarget,
      'humTarget': humTarget,
      'tempHyst': tempHyst,
      'humHyst': humHyst,
      'deviceName': deviceName,
    };
  }

  String toJsonString() => jsonEncode(toJson());

  static String sanitizeDeviceName(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return defaultDeviceName;
    }
    final cleaned = raw.trim().replaceAll(RegExp(r'[^\x20-\x7E]'), '');
    if (cleaned.isEmpty) {
      return defaultDeviceName;
    }
    return cleaned.length > maxDeviceNameLength
        ? cleaned.substring(0, maxDeviceNameLength)
        : cleaned;
  }
}
