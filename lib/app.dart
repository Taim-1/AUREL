import 'dart:io';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'data/app_controller.dart';
import 'presentation/home_screen.dart';
import 'theme/aurel_theme.dart';

class AurelApp extends StatelessWidget {
  const AurelApp({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AurelController>(
      builder: (context, app, _) {
        final palette = app.theme;
        final wallpaper = app.wallpaperPath;
        return MaterialApp(
          title: 'AUREL',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            brightness: Brightness.dark,
            scaffoldBackgroundColor: palette.background,
            colorScheme: ColorScheme.dark(
              primary: palette.accent,
              secondary: palette.secondary,
              surface: palette.surface,
            ),
            sliderTheme: SliderThemeData(
              activeTrackColor: palette.accent,
              thumbColor: palette.secondary,
              inactiveTrackColor: Colors.white24,
            ),
          ),
          home: DecoratedBox(
            decoration: BoxDecoration(
              color: palette.background,
              image: wallpaper == null
                  ? null
                  : DecorationImage(
                      image: FileImage(File(wallpaper)),
                      fit: BoxFit.cover,
                      opacity: 0.24,
                    ),
            ),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    palette.background.withValues(alpha: 0.78),
                    palette.background.withValues(alpha: 0.94),
                  ],
                ),
              ),
              child: const HomeScreen(),
            ),
          ),
        );
      },
    );
  }
}
