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
              backgroundColor: palette.background.withValues(alpha: 0.76),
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
          ),
          home: const HomeScreen(),
          builder: (context, child) => DecoratedBox(
            decoration: BoxDecoration(
              color: palette.background,
              image: wallpaper == null
                  ? null
                  : DecorationImage(
                      image: FileImage(File(wallpaper)),
                      fit: BoxFit.cover,
                      opacity: 0.40,
                    ),
            ),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    palette.background.withValues(alpha: 0.62),
                    palette.background.withValues(alpha: 0.82),
                  ],
                ),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  IgnorePointer(
                    child: CustomPaint(
                      painter: _AurelLightStreaksPainter(palette.accent),
                    ),
                  ),
                  child ?? const SizedBox.shrink(),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}


/// A restrained pair of champagne light paths that gives the canvas
/// the same flowing character as AUREL's approved brand artwork.
class _AurelLightStreaksPainter extends CustomPainter {
  const _AurelLightStreaksPainter(this.accent);

  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final fine = Paint()
      ..color = accent.withValues(alpha: 0.055)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..strokeCap = StrokeCap.round;

    final soft = Paint()
      ..color = accent.withValues(alpha: 0.022)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;

    final upper = Path()
      ..moveTo(size.width * 0.72, -size.height * 0.02)
      ..cubicTo(
        size.width * 0.58,
        size.height * 0.10,
        size.width * 0.88,
        size.height * 0.17,
        size.width * 1.04,
        size.height * 0.30,
      );

    final lower = Path()
      ..moveTo(size.width * 0.96, size.height * 0.56)
      ..cubicTo(
        size.width * 0.73,
        size.height * 0.66,
        size.width * 0.84,
        size.height * 0.82,
        size.width * 0.60,
        size.height * 1.02,
      );

    canvas.drawPath(upper, soft);
    canvas.drawPath(lower, soft);
    canvas.drawPath(upper, fine);
    canvas.drawPath(lower, fine);
  }

  @override
  bool shouldRepaint(covariant _AurelLightStreaksPainter oldDelegate) =>
      oldDelegate.accent != accent;
}
