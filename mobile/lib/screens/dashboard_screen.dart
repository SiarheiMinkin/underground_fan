import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ble/ble_service.dart';
import '../models/device_state.dart';
import '../models/storage_assessment.dart';
import 'history_screen.dart';
import 'scan_screen.dart';
import 'settings_screen.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ble = context.watch<BleController>();
    final status = ble.status;

    if (ble.connectionState != BleConnectionState.connected) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const ScanScreen()),
        );
      });
    }

    final assessment = status == null
        ? null
        : StorageAssessment.fromBasement(
            temperature: status.t1,
            humidity: status.h1,
            settings: ble.settings,
          );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Подвал'),
        actions: [
          IconButton(
            tooltip: 'История',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const HistoryScreen()),
              );
            },
            icon: const Icon(Icons.history),
          ),
          IconButton(
            tooltip: 'Настройки',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
            icon: const Icon(Icons.tune),
          ),
          IconButton(
            tooltip: 'Отключиться',
            onPressed: () async {
              await ble.disconnect();
              if (!context.mounted) return;
              Navigator.of(context).pushReplacement(
                MaterialPageRoute(builder: (_) => const ScanScreen()),
              );
            },
            icon: const Icon(Icons.bluetooth_disabled),
          ),
        ],
      ),
      body: status == null
          ? const Center(child: Text('Ожидание телеметрии…'))
          : Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _FanStatusBanner(fanOn: status.fanOn),
                  const SizedBox(height: 12),
                  if (assessment != null) ...[
                    _StorageBanner(assessment: assessment),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    'Режим управления: ${status.mode.labelRu}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: _SensorBlock(
                          title: 'Подвал',
                          temperature: status.t1,
                          humidity: status.h1,
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: _SensorBlock(
                          title: 'Улица',
                          temperature: status.t2,
                          humidity: status.h2,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    'Управление',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Авто — по датчикам. Вкл/Выкл — принудительно.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  SegmentedButton<FanMode>(
                    segments: const [
                      ButtonSegment(
                        value: FanMode.auto,
                        label: Text('Авто'),
                        icon: Icon(Icons.auto_mode),
                      ),
                      ButtonSegment(
                        value: FanMode.on,
                        label: Text('Вкл'),
                        icon: Icon(Icons.power),
                      ),
                      ButtonSegment(
                        value: FanMode.off,
                        label: Text('Выкл'),
                        icon: Icon(Icons.power_off),
                      ),
                    ],
                    selected: {status.mode},
                    onSelectionChanged: (selected) {
                      ble.setFanMode(selected.first);
                    },
                  ),
                  if (ble.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      ble.errorMessage!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }
}

class _StorageBanner extends StatelessWidget {
  const _StorageBanner({required this.assessment});

  final StorageAssessment assessment;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: assessment.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.eco, color: assessment.color, size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    assessment.title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: assessment.color,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    assessment.detail,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FanStatusBanner extends StatelessWidget {
  const _FanStatusBanner({required this.fanOn});

  final bool? fanOn;

  @override
  Widget build(BuildContext context) {
    final unknown = fanOn == null;
    final on = fanOn == true;
    final color = unknown
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : on
            ? const Color(0xFF2E7D32)
            : Theme.of(context).colorScheme.onSurfaceVariant;
    final bg = on
        ? const Color(0xFF2E7D32).withValues(alpha: 0.12)
        : Theme.of(context).colorScheme.surfaceContainerHighest;

    final title = unknown
        ? 'Нет данных'
        : on
            ? 'Вентилятор работает'
            : 'Вентилятор остановлен';
    final badge = unknown ? '—' : (on ? 'ВКЛ' : 'ВЫКЛ');

    return DecoratedBox(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
        child: Row(
          children: [
            Icon(
              unknown
                  ? Icons.help_outline
                  : on
                      ? Icons.cyclone
                      : Icons.mode_fan_off,
              size: 40,
              color: color,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Сейчас',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: color,
                        ),
                  ),
                  Text(
                    title,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                  ),
                ],
              ),
            ),
            Text(
              badge,
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: color,
                    letterSpacing: 1.2,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SensorBlock extends StatelessWidget {
  const _SensorBlock({
    required this.title,
    required this.temperature,
    required this.humidity,
  });

  final String title;
  final double? temperature;
  final double? humidity;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleLarge),
        const SizedBox(height: 10),
        Row(
          children: [
            Icon(Icons.thermostat, size: 22, color: muted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                formatTemp(temperature),
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Icon(Icons.water_drop, size: 22, color: muted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                formatHumidity(humidity),
                style: theme.textTheme.titleLarge,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
