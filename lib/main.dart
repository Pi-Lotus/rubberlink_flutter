import 'package:flutter/material.dart';

import 'core/storage/app_storage.dart';
import 'screens/grower/grower_home_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Load what was saved on this device before Home appears.
  await AppStorage.instance.init();
  runApp(const RubberLinkApp());
}

class RubberLinkApp extends StatelessWidget {
  const RubberLinkApp({super.key});

  static const Color primaryGreen = Color(0xFF1F6B45);

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'RubberLink',
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: primaryGreen),
        scaffoldBackgroundColor: const Color(0xFFF3F6F3),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: Color(0xFF1D2420),
          elevation: 0,
          surfaceTintColor: Colors.transparent,
        ),
      ),
      home: const GrowerHomePage(),
    );
  }
}
