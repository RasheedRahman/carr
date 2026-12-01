import 'package:flutter/material.dart';

import 'core/theme.dart';
import 'services/api_service.dart';
import 'core/service_locator.dart';
import 'routes.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await ApiService.loadSession();
  await configureDependencies();
  await ThemeController.load();
  runApp(const CarrApp());
}

class CarrApp extends StatelessWidget {
  const CarrApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.mode,
      builder: (context, mode, _) => MaterialApp.router(
        title: 'Carr',
        debugShowCheckedModeBanner: false,
        theme: CarrTheme.light,
        darkTheme: CarrTheme.dark,
        themeMode: mode,
        routerConfig: router,
      ),
    );
  }
}
