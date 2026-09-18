import 'package:flutter/material.dart';

import 'settings.dart';

enum StorageQuality {
  unknown,
  excellent,
  good,
  fair,
  poor,
}

class StorageAssessment {
  const StorageAssessment({
    required this.quality,
    required this.title,
    required this.detail,
    required this.color,
  });

  final StorageQuality quality;
  final String title;
  final String detail;
  final Color color;

  factory StorageAssessment.fromBasement({
    required double? temperature,
    required double? humidity,
    required FanSettings settings,
  }) {
    if (temperature == null || humidity == null) {
      return const StorageAssessment(
        quality: StorageQuality.unknown,
        title: 'Нет данных для оценки',
        detail: 'Дождитесь показаний датчика подвала',
        color: Color(0xFF757575),
      );
    }

    final tempDelta = (temperature - settings.tempTarget).abs();
    final humDelta = (humidity - settings.humTarget).abs();
    final frost = temperature < 0;
    final tooHot = temperature > settings.tempTarget + settings.tempHyst * 2;
    final tooDry = humidity < settings.humTarget - settings.humHyst * 2;
    final tooWet = humidity > 98;

    if (frost) {
      return const StorageAssessment(
        quality: StorageQuality.poor,
        title: 'Плохо для овощей',
        detail: 'Слишком холодно — риск подмерзания',
        color: Color(0xFFC62828),
      );
    }
    if (tooHot) {
      return const StorageAssessment(
        quality: StorageQuality.poor,
        title: 'Плохо для овощей',
        detail: 'В подвале слишком тепло',
        color: Color(0xFFC62828),
      );
    }
    if (tooDry) {
      return const StorageAssessment(
        quality: StorageQuality.poor,
        title: 'Плохо для овощей',
        detail: 'Слишком сухо — овощи могут вянуть',
        color: Color(0xFFC62828),
      );
    }
    if (tooWet) {
      return const StorageAssessment(
        quality: StorageQuality.fair,
        title: 'Условия средние',
        detail: 'Очень высокая влажность — следите за плесенью',
        color: Color(0xFFF9A825),
      );
    }

    if (tempDelta <= settings.tempHyst && humDelta <= settings.humHyst) {
      return const StorageAssessment(
        quality: StorageQuality.excellent,
        title: 'Отлично для хранения',
        detail: 'Температура и влажность в целевом диапазоне',
        color: Color(0xFF2E7D32),
      );
    }

    if (tempDelta <= settings.tempHyst * 2 &&
        humDelta <= settings.humHyst * 2) {
      return const StorageAssessment(
        quality: StorageQuality.good,
        title: 'Хорошие условия',
        detail: 'Показатели близки к целевым',
        color: Color(0xFF558B2F),
      );
    }

    return const StorageAssessment(
      quality: StorageQuality.fair,
      title: 'Условия средние',
      detail: 'Есть отклонение от целевых температуры или влажности',
      color: Color(0xFFF9A825),
    );
  }
}
