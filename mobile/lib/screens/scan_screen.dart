import 'package:flutter/material.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:provider/provider.dart';

import '../ble/ble_service.dart';
import '../models/settings.dart';
import 'dashboard_screen.dart';

class ScanScreen extends StatelessWidget {
  const ScanScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ble = context.watch<BleController>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Подвал · вентилятор'),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Поиск контроллера вентиляции по Bluetooth',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: ble.connectionState == BleConnectionState.scanning
                  ? null
                  : () => ble.startScan(),
              icon: ble.connectionState == BleConnectionState.scanning
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.bluetooth_searching),
              label: Text(
                ble.connectionState == BleConnectionState.scanning
                    ? 'Сканирование…'
                    : 'Найти устройство',
              ),
            ),
            if (ble.errorMessage != null) ...[
              const SizedBox(height: 12),
              Text(
                ble.errorMessage!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 20),
            Expanded(
              child: ble.scanResults.isEmpty
                  ? Center(
                      child: Text(
                        ble.connectionState == BleConnectionState.scanning
                            ? 'Ищем контроллер…'
                            : 'Устройства не найдены',
                        style: Theme.of(context).textTheme.bodyLarge,
                      ),
                    )
                  : ListView.separated(
                      itemCount: ble.scanResults.length,
                      separatorBuilder: (context, index) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final result = ble.scanResults[index];
                        return _DeviceTile(
                          result: result,
                          busy: ble.connectionState ==
                              BleConnectionState.connecting,
                          onTap: () async {
                            await ble.connect(result.device);
                            if (!context.mounted) return;
                            if (ble.connectionState ==
                                BleConnectionState.connected) {
                              await Navigator.of(context).pushReplacement(
                                MaterialPageRoute(
                                  builder: (_) => const DashboardScreen(),
                                ),
                              );
                            }
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DeviceTile extends StatelessWidget {
  const _DeviceTile({
    required this.result,
    required this.busy,
    required this.onTap,
  });

  final ScanResult result;
  final bool busy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = result.advertisementData.advName.isNotEmpty
        ? result.advertisementData.advName
        : result.device.platformName;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.memory),
      title: Text(name.isEmpty ? FanSettings.defaultDeviceName : name),
      subtitle: Text('${result.device.remoteId} · RSSI ${result.rssi}'),
      trailing: busy
          ? const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.chevron_right),
      onTap: busy ? null : onTap,
    );
  }
}
