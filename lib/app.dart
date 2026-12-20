import 'package:flutter/material.dart';

import 'config/app_config.dart';
import 'core/theme/app_theme.dart';
import 'state/app_scope.dart';
import 'state/app_services.dart';
import 'ui/shell/app_shell.dart';

class LyrApp extends StatelessWidget {
  const LyrApp({super.key, required this.services});

  final AppServices services;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: services.settings,
      builder: (context, _) {
        final settings = services.settings;
        return AppScope(
          services: services,
          child: MaterialApp(
            title: AppConfig.appName,
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(settings.accentColor),
            darkTheme: AppTheme.dark(settings.accentColor, pureBlack: settings.pureBlack),
            themeMode: settings.themeMode,
            home: const AppShell(),
          ),
        );
      },
    );
  }
}
