import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ble/ble_service.dart';
import '../models/history_entry.dart';
import '../models/device_state.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await context.read<BleController>().loadAllHistory();
    } catch (e) {
      _error = e.toString();
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  String _titleFor(HistoryEntry e, int indexFromNewest) {
    final dt = e.dateTime;
    if (dt != null) {
      final local = dt.toLocal();
      final d =
          '${local.day.toString().padLeft(2, '0')}.${local.month.toString().padLeft(2, '0')} '
          '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
      return d;
    }
    if (indexFromNewest == 0) {
      return 'Последняя запись';
    }
    return '$indexFromNewest ч назад';
  }

  @override
  Widget build(BuildContext context) {
    final ble = context.watch<BleController>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('История'),
        actions: [
          IconButton(
            tooltip: 'Обновить',
            onPressed: _loading ? null : _reload,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : ble.history.isEmpty
                  ? const Center(child: Text('Пока нет записей'))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                          child: Text(
                            '${ble.historyTotal} из ${ble.historyCapacity} ч '
                            '(старые перезаписываются)',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                        Expanded(
                          child: ListView.separated(
                            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                            itemCount: ble.history.length,
                            separatorBuilder: (context, index) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final e = ble.history[index];
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                title: Text(_titleFor(e, index)),
                                subtitle: Text(
                                  'Подвал ${formatTemp(e.t1)}  ${formatHumidity(e.h1)}   ·   '
                                  'Улица ${formatTemp(e.t2)}  ${formatHumidity(e.h2)}',
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
    );
  }
}
