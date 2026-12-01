import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'core/service_locator.dart';
import 'routes.dart';
import 'services/api_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await configureDependencies();
  await DriverApiService.loadSession();
  await ThemeController.load();
  runApp(const CarrDriverApp());
}

class CarrDriverApp extends StatelessWidget {
  const CarrDriverApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.mode,
      builder: (context, mode, _) => MaterialApp.router(
        title: 'Carr Driver',
        debugShowCheckedModeBanner: false,
        theme: CarrTheme.light,
        darkTheme: CarrTheme.dark,
        themeMode: mode,
        routerConfig: driverRouter,
      ),
    );
  }
}
