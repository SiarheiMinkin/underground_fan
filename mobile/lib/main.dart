import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'ble/ble_service.dart';
import 'screens/scan_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const UndergroundFanApp());
}

class UndergroundFanApp extends StatelessWidget {
  const UndergroundFanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (_) => BleController(),
      child: MaterialApp(
        title: 'Подвал',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF3D5A40),
            brightness: Brightness.light,
          ),
          useMaterial3: true,
        ),
        home: const ScanScreen(),
      ),
    );
  }
}
