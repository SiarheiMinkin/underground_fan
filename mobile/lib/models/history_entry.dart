import 'device_state.dart';

class HistoryEntry {
  const HistoryEntry({
    required this.ts,
    required this.t1,
    required this.h1,
    required this.t2,
    required this.h2,
  });

  final int ts;
  final double? t1;
  final double? h1;
  final double? t2;
  final double? h2;

  factory HistoryEntry.fromJson(Map<String, dynamic> json) {
    return HistoryEntry(
      ts: (json['ts'] as num?)?.toInt() ?? 0,
      t1: parseSensorValue(json['t1']),
      h1: parseSensorValue(json['h1']),
      t2: parseSensorValue(json['t2']),
      h2: parseSensorValue(json['h2']),
    );
  }

  DateTime? get dateTime =>
      ts > 1700000000 ? DateTime.fromMillisecondsSinceEpoch(ts * 1000) : null;
}

class HistoryPage {
  const HistoryPage({
    required this.total,
    required this.capacity,
    required this.offset,
    required this.items,
  });

  final int total;
  final int capacity;
  final int offset;
  final List<HistoryEntry> items;

  factory HistoryPage.fromJson(Map<String, dynamic> json) {
    final raw = json['items'] as List<dynamic>? ?? const [];
    return HistoryPage(
      total: (json['total'] as num?)?.toInt() ?? 0,
      capacity: (json['capacity'] as num?)?.toInt() ?? 168,
      offset: (json['offset'] as num?)?.toInt() ?? 0,
      items: raw
          .whereType<Map<String, dynamic>>()
          .map(HistoryEntry.fromJson)
          .toList(),
    );
  }
}
