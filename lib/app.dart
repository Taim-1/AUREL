import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'data/app_controller.dart';
import 'presentation/home_screen.dart';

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
              onPrimary: palette.background,
              secondary: palette.secondary,
              onSecondary: palette.background,
              surface: palette.surface,
              onSurface: Colors.white,
            ),
            appBarTheme: AppBarTheme(
              backgroundColor: palette.background.withValues(alpha: 0.88),
              foregroundColor: Colors.white,
              elevation: 0,
              centerTitle: false,
            ),
            cardTheme: CardThemeData(
              color: palette.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              margin: const EdgeInsets.symmetric(vertical: 5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
                side: BorderSide(color: palette.secondary.withValues(alpha: 0.10)),
              ),
            ),
            iconTheme: IconThemeData(color: palette.secondary),
            listTileTheme: ListTileThemeData(
              iconColor: palette.accent,
              textColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            navigationBarTheme: NavigationBarThemeData(
              backgroundColor: palette.surface.withValues(alpha: 0.96),
              indicatorColor: palette.accent.withValues(alpha: 0.18),
              iconTheme: WidgetStateProperty.resolveWith((states) =>
                IconThemeData(
                  color: states.contains(WidgetState.selected) ? palette.accent : Colors.white60,
                ),
              ),
              labelTextStyle: WidgetStateProperty.resolveWith((states) =>
                TextStyle(
                  color: states.contains(WidgetState.selected) ? palette.secondary : Colors.white60,
                  fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
            filledButtonTheme: FilledButtonThemeData(
              style: FilledButton.styleFrom(
                backgroundColor: palette.accent,
                foregroundColor: palette.background,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              ),
            ),
            sliderTheme: SliderThemeData(
              activeTrackColor: palette.accent,
              thumbColor: palette.secondary,
              inactiveTrackColor: Colors.white24,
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
