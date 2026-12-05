import 'package:material_ui/material_ui.dart';

/// AUREL's visual identity is intentionally fixed: charcoal and champagne.
/// A selected wallpaper may gently influence dark surfaces, never the brand
/// accent, typography, or overall identity.
class AurelThemeData {
  const AurelThemeData({
    required this.id,
    required this.name,
    required this.background,
    required this.surface,
    required this.accent,
    required this.secondary,
  });

  final String id;
  final String name;
  final Color background;
  final Color surface;
  final Color accent;
  final Color secondary;

  static const Color champagne = Color(0xFFD9BC91);
  static const Color champagneLight = Color(0xFFF1DEC1);

  factory AurelThemeData.fromWallpaper({
    required Color dominant,
    required Color accent,
    required Color secondary,
  }) {
    // Keep photo influence subtle and dark so text remains readable and the
    // champagne identity stays unmistakably AUREL.
    final muted = Color.lerp(dominant, const Color(0xFF080809), 0.78)!;
    return AurelThemeData(
      id: 'custom',
      name: 'AUREL · Wallpaper',
      background: Color.lerp(const Color(0xFF080809), muted, 0.24)!,
      surface: Color.lerp(const Color(0xFF17171A), muted, 0.20)!,
      accent: champagne,
      secondary: champagneLight,
    );
  }

  static const presets = <String, AurelThemeData>{
    'champagne': AurelThemeData(
      id: 'champagne',
      name: 'AUREL · Champagne Noir',
      background: Color(0xFF080809),
      surface: Color(0xFF17171A),
      accent: champagne,
      secondary: champagneLight,
    ),
  };
}
