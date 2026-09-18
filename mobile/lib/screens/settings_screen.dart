import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ble/ble_service.dart';
import '../models/settings.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late FanSettings _draft;
  late TextEditingController _nameController;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _draft = context.read<BleController>().settings;
    _nameController = TextEditingController(text: _draft.deviceName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
      _draft = _draft.copyWith(deviceName: _nameController.text);
    });
    try {
      await context.read<BleController>().writeSettings(_draft);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Настройки сохранены. Новое имя Bluetooth видно после переподключения.',
          ),
        ),
      );
      Navigator.of(context).pop();
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Параметры'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
        children: [
          Text(
            'Bluetooth',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _nameController,
            maxLength: FanSettings.maxDeviceNameLength,
            decoration: const InputDecoration(
              labelText: 'Имя устройства',
              hintText: FanSettings.defaultDeviceName,
              border: OutlineInputBorder(),
              helperText: 'Латиница и цифры, до 20 символов',
            ),
            textInputAction: TextInputAction.done,
            onChanged: (value) {
              _draft = _draft.copyWith(deviceName: value);
            },
          ),
          const SizedBox(height: 20),
          Text(
            'Цели и гистерезисы для авто-режима',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 20),
          _SliderField(
            label: 'Целевая температура',
            valueLabel: '${_draft.tempTarget.toStringAsFixed(1)} °C',
            value: _draft.tempTarget,
            min: 0,
            max: 15,
            divisions: 30,
            onChanged: (v) => setState(
              () => _draft = _draft.copyWith(tempTarget: v),
            ),
          ),
          _SliderField(
            label: 'Целевая влажность',
            valueLabel: '${_draft.humTarget.toStringAsFixed(0)} %',
            value: _draft.humTarget,
            min: 50,
            max: 100,
            divisions: 50,
            onChanged: (v) => setState(
              () => _draft = _draft.copyWith(humTarget: v),
            ),
          ),
          _SliderField(
            label: 'Гистерезис температуры',
            valueLabel: '${_draft.tempHyst.toStringAsFixed(1)} °C',
            value: _draft.tempHyst,
            min: 0.2,
            max: 5,
            divisions: 24,
            onChanged: (v) => setState(
              () => _draft = _draft.copyWith(tempHyst: v),
            ),
          ),
          _SliderField(
            label: 'Гистерезис влажности',
            valueLabel: '${_draft.humHyst.toStringAsFixed(0)} %',
            value: _draft.humHyst,
            min: 1,
            max: 15,
            divisions: 14,
            onChanged: (v) => setState(
              () => _draft = _draft.copyWith(humHyst: v),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Сохранить'),
          ),
        ],
      ),
    );
  }
}

class _SliderField extends StatelessWidget {
  const _SliderField({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(label)),
              Text(
                valueLabel,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ],
          ),
          Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: divisions,
            label: valueLabel,
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
