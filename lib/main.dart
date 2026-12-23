import 'dart:io';
import 'package:flutter/material.dart';
import 'screens/main_shell.dart';
import 'services/ios_media_engine_service.dart';
import 'services/media_engine_service.dart';
import 'services/storage_repository.dart';
import 'state/app_controller.dart';
import 'theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final controller = AppController(
    engineService: Platform.isAndroid
        ? NativeMediaEngineService()
        : IosMediaEngineService(),
    storageRepository: StorageRepository(),
  );
  await controller.bootstrap();
  runApp(MedyaIndirApp(controller: controller));
}

class MedyaIndirApp extends StatelessWidget {
  const MedyaIndirApp({super.key, required this.controller});

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        return MaterialApp(
          title: 'Medyaİndir',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: controller.settings.themeMode,
          home: MainShell(controller: controller),
        );
      },
    );
  }
}
