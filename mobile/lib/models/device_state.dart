enum FanMode {
  auto,
  on,
  off;

  static FanMode fromString(String? value) {
    switch (value) {
      case 'on':
        return FanMode.on;
      case 'off':
        return FanMode.off;
      case 'auto':
      default:
        return FanMode.auto;
    }
  }

  String get wireValue {
    switch (this) {
      case FanMode.on:
        return 'on';
      case FanMode.off:
        return 'off';
      case FanMode.auto:
        return 'auto';
    }
  }

  String get labelRu {
    switch (this) {
      case FanMode.on:
        return 'Вкл';
      case FanMode.off:
        return 'Выкл';
      case FanMode.auto:
        return 'Авто';
    }
  }
}

double? parseSensorValue(dynamic raw) {
  if (raw == null) {
    return null;
  }
  if (raw is num) {
    final value = raw.toDouble();
    if (value.isNaN || value.isInfinite) {
      return null;
    }
    return value;
  }
  return null;
}

String formatTemp(double? value) {
  if (value == null) {
    return '—';
  }
  return '${value.toStringAsFixed(1)} °C';
}

String formatHumidity(double? value) {
  if (value == null) {
    return '—';
  }
  return '${value.toStringAsFixed(0)} %';
}

class DeviceStatus {
  const DeviceStatus({
    required this.t1,
    required this.h1,
    required this.t2,
    required this.h2,
    required this.fanOn,
    required this.mode,
  });

  final double? t1;
  final double? h1;
  final double? t2;
  final double? h2;
  final bool? fanOn;
  final FanMode mode;

  factory DeviceStatus.fromJson(Map<String, dynamic> json) {
    bool? fanOn;
    if (json.containsKey('fan') && json['fan'] != null) {
      fanOn = (json['fan'] as num?)?.toInt() == 1 || json['fan'] == true;
    }

    return DeviceStatus(
      t1: parseSensorValue(json['t1']),
      h1: parseSensorValue(json['h1']),
      t2: parseSensorValue(json['t2']),
      h2: parseSensorValue(json['h2']),
      fanOn: fanOn,
      mode: FanMode.fromString(json['mode'] as String?),
    );
  }
}
