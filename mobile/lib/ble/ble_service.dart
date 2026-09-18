import 'dart:async';
import 'dart:convert';

import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/device_state.dart';
import '../models/history_entry.dart';
import '../models/settings.dart';
import 'protocol.dart';

enum BleConnectionState {
  disconnected,
  scanning,
  connecting,
  connected,
}

class BleController extends ChangeNotifier {
  BleConnectionState connectionState = BleConnectionState.disconnected;
  List<ScanResult> scanResults = [];
  DeviceStatus? status;
  FanSettings settings = FanSettings.defaults();
  List<HistoryEntry> history = [];
  int historyTotal = 0;
  int historyCapacity = 168;
  String? errorMessage;
  BluetoothDevice? connectedDevice;

  StreamSubscription<List<ScanResult>>? _scanSub;
  StreamSubscription<List<int>>? _statusSub;
  StreamSubscription<List<int>>? _historySub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  BluetoothCharacteristic? _statusChar;
  BluetoothCharacteristic? _settingsChar;
  BluetoothCharacteristic? _commandChar;
  BluetoothCharacteristic? _historyChar;
  Completer<HistoryPage>? _historyWait;

  Future<bool> ensurePermissions() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return true;
    }

    final sdkInt = (await DeviceInfoPlugin().androidInfo).version.sdkInt;

    final permissions = <Permission>[
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
    ];

    // До Android 12 для BLE-скана нужна геолокация (в манифесте maxSdkVersion=30).
    if (sdkInt < 31) {
      permissions.add(Permission.locationWhenInUse);
      permissions.add(Permission.bluetooth);
    }

    final statuses = await permissions.request();
    return statuses.values.every((s) => s.isGranted || s.isLimited);
  }

  Future<void> startScan() async {
    errorMessage = null;
    final ok = await ensurePermissions();
    if (!ok) {
      errorMessage = 'Нужны разрешения Bluetooth';
      notifyListeners();
      return;
    }

    final adapterSupported = await FlutterBluePlus.isSupported;
    if (!adapterSupported) {
      errorMessage = 'BLE не поддерживается на этом устройстве';
      notifyListeners();
      return;
    }

    // adapterStateNow часто ещё unknown сразу после старта — ждём реальное состояние.
    BluetoothAdapterState adapterState = FlutterBluePlus.adapterStateNow;
    if (adapterState == BluetoothAdapterState.unknown) {
      try {
        adapterState = await FlutterBluePlus.adapterState
            .firstWhere((s) => s != BluetoothAdapterState.unknown)
            .timeout(const Duration(seconds: 5));
      } on TimeoutException {
        errorMessage = 'Не удалось определить состояние Bluetooth';
        notifyListeners();
        return;
      }
    }

    if (adapterState != BluetoothAdapterState.on) {
      try {
        await FlutterBluePlus.turnOn(timeout: 15);
        adapterState = await FlutterBluePlus.adapterState
            .firstWhere((s) => s == BluetoothAdapterState.on)
            .timeout(const Duration(seconds: 15));
      } catch (_) {
        errorMessage = 'Включите Bluetooth';
        notifyListeners();
        return;
      }
    }

    scanResults = [];
    connectionState = BleConnectionState.scanning;
    notifyListeners();

    await _scanSub?.cancel();
    _scanSub = FlutterBluePlus.onScanResults.listen((results) {
      final serviceGuid = Guid(BleProtocol.serviceUuid);
      scanResults = results.where((r) {
        final uuids = r.advertisementData.serviceUuids;
        if (uuids.any((u) => u == serviceGuid)) {
          return true;
        }
        // Fallback: старые прошивки / имя по умолчанию.
        final name = r.advertisementData.advName.isNotEmpty
            ? r.advertisementData.advName
            : r.device.platformName;
        return name.contains(BleProtocol.defaultDeviceName);
      }).toList();
      notifyListeners();
    }, onError: (Object e) {
      errorMessage = e.toString();
      notifyListeners();
    });

    await FlutterBluePlus.startScan(
      timeout: const Duration(seconds: 8),
    );

    connectionState = BleConnectionState.disconnected;
    notifyListeners();
  }

  Future<void> stopScan() async {
    await FlutterBluePlus.stopScan();
    await _scanSub?.cancel();
    _scanSub = null;
    if (connectionState == BleConnectionState.scanning) {
      connectionState = BleConnectionState.disconnected;
      notifyListeners();
    }
  }

  Future<void> connect(BluetoothDevice device) async {
    errorMessage = null;
    await stopScan();
    connectionState = BleConnectionState.connecting;
    notifyListeners();

    try {
      await device.connect(timeout: const Duration(seconds: 12));
      connectedDevice = device;

      await _connSub?.cancel();
      _connSub = device.connectionState.listen((state) {
        if (state == BluetoothConnectionState.disconnected) {
          _clearConnection(notify: true);
        }
      });

      final services = await device.discoverServices();
      final service = services.firstWhere(
        (s) => s.uuid == Guid(BleProtocol.serviceUuid),
        orElse: () => throw StateError('Сервис UndergroundFan не найден'),
      );

      _statusChar = service.characteristics.firstWhere(
        (c) => c.uuid == Guid(BleProtocol.statusUuid),
      );
      _settingsChar = service.characteristics.firstWhere(
        (c) => c.uuid == Guid(BleProtocol.settingsUuid),
      );
      _commandChar = service.characteristics.firstWhere(
        (c) => c.uuid == Guid(BleProtocol.commandUuid),
      );
      _historyChar = service.characteristics.firstWhere(
        (c) => c.uuid == Guid(BleProtocol.historyUuid),
      );

      await _statusChar!.setNotifyValue(true);
      await _statusSub?.cancel();
      _statusSub = _statusChar!.onValueReceived.listen(_onStatusBytes);

      await _historyChar!.setNotifyValue(true);
      await _historySub?.cancel();
      _historySub = _historyChar!.onValueReceived.listen(_onHistoryBytes);

      final settingsBytes = await _settingsChar!.read();
      _onSettingsBytes(settingsBytes);

      await syncTime();

      connectionState = BleConnectionState.connected;
      notifyListeners();
    } catch (e) {
      errorMessage = 'Не удалось подключиться: $e';
      await disconnect();
    }
  }

  void _onStatusBytes(List<int> bytes) {
    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      status = DeviceStatus.fromJson(json);
      notifyListeners();
    } catch (_) {
      // Ignore malformed notify payloads.
    }
  }

  void _onSettingsBytes(List<int> bytes) {
    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      settings = FanSettings.fromJson(json);
      notifyListeners();
    } catch (_) {
      // Ignore malformed settings.
    }
  }

  void _onHistoryBytes(List<int> bytes) {
    try {
      final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      final page = HistoryPage.fromJson(json);
      historyTotal = page.total;
      historyCapacity = page.capacity;
      if (page.offset == 0) {
        history = List.of(page.items);
      } else {
        history = [...history, ...page.items];
      }
      _historyWait?.complete(page);
      _historyWait = null;
      notifyListeners();
    } catch (e) {
      _historyWait?.completeError(e);
      _historyWait = null;
    }
  }

  Future<void> writeSettings(FanSettings next) async {
    if (_settingsChar == null) {
      throw StateError('Нет соединения');
    }
    final bytes = utf8.encode(next.toJsonString());
    await _settingsChar!.write(bytes, withoutResponse: false);
    settings = next;
    notifyListeners();
  }

  Future<void> setFanMode(FanMode mode) async {
    if (_commandChar == null) {
      throw StateError('Нет соединения');
    }
    final payload = jsonEncode({'fanMode': mode.wireValue});
    await _commandChar!.write(utf8.encode(payload), withoutResponse: false);
  }

  Future<void> syncTime() async {
    if (_commandChar == null) {
      return;
    }
    final epoch = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final payload = jsonEncode({'syncTime': epoch});
    await _commandChar!.write(utf8.encode(payload), withoutResponse: false);
  }

  Future<void> loadHistory({int offset = 0, int count = 24}) async {
    if (_historyChar == null) {
      throw StateError('Нет соединения');
    }
    final wait = Completer<HistoryPage>();
    _historyWait = wait;
    final payload = jsonEncode({'offset': offset, 'count': count});
    await _historyChar!.write(utf8.encode(payload), withoutResponse: false);

    // Fallback read if notify is delayed.
    Future<void>.delayed(const Duration(milliseconds: 400), () async {
      if (!wait.isCompleted) {
        try {
          final bytes = await _historyChar!.read();
          _onHistoryBytes(bytes);
        } catch (e) {
          if (!wait.isCompleted) {
            wait.completeError(e);
            _historyWait = null;
          }
        }
      }
    });

    await wait.future.timeout(const Duration(seconds: 5));
  }

  Future<void> loadAllHistory() async {
    history = [];
    historyTotal = 0;
    notifyListeners();
    await loadHistory(offset: 0, count: 24);
    while (history.length < historyTotal) {
      await loadHistory(offset: history.length, count: 24);
    }
  }

  Future<void> disconnect() async {
    final device = connectedDevice;
    await _clearConnection(notify: false);
    if (device != null) {
      try {
        await device.disconnect();
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _clearConnection({required bool notify}) async {
    await _statusSub?.cancel();
    _statusSub = null;
    await _historySub?.cancel();
    _historySub = null;
    await _connSub?.cancel();
    _connSub = null;
    _statusChar = null;
    _settingsChar = null;
    _commandChar = null;
    _historyChar = null;
    connectedDevice = null;
    status = null;
    history = [];
    historyTotal = 0;
    connectionState = BleConnectionState.disconnected;
    if (notify) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    unawaited(disconnect());
    unawaited(_scanSub?.cancel());
    super.dispose();
  }
}
