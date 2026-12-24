import 'dart:io';

import 'package:camera_android/camera_android.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/home_shell.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (Platform.isAndroid) {
    // Use official Camera2 backend so auxiliary ultra-wide / tele lens IDs
    // (such as Xiaomi's 0.6x lens) can be opened directly.
    AndroidCamera.registerWith();
  }
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
  ]);
  await ThemeController.instance.load();
  runApp(const TimestampCameraApp());
}

class TimestampCameraApp extends StatelessWidget {
  const TimestampCameraApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: ThemeController.instance,
      builder: (_, mode, _) => MaterialApp(
        title: 'HRealCam',
        debugShowCheckedModeBanner: false,
        themeMode: mode,
        theme: AppTheme.lightTheme,
        darkTheme: AppTheme.darkTheme,
        home: const HomeShell(),
      ),
    );
  }
}
