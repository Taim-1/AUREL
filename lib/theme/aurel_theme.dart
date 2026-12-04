import 'package:material_ui/material_ui.dart';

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

  factory AurelThemeData.fromWallpaper({required Color dominant, required Color accent, required Color secondary}) {
    final a = accent.computeLuminance() < 0.30 ? Color.lerp(accent, Colors.white, 0.42)! : accent.computeLuminance() > 0.88 ? Color.lerp(accent, Colors.black, 0.12)! : accent;
    final s = secondary.computeLuminance() < 0.42 ? Color.lerp(secondary, Colors.white, 0.48)! : secondary;
    return AurelThemeData(id: 'custom', name: 'Wallpaper Colors', background: Color.lerp(Colors.black, dominant, 0.22)!, surface: Color.lerp(Colors.black, dominant, 0.40)!, accent: a, secondary: s);
  }

  static const presets = <String, AurelThemeData>{
    'champagne': AurelThemeData(
      id: 'champagne',
      name: 'Champagne Noir',
      background: Color(0xFF080809),
      surface: Color(0xFF17171A),
      accent: Color(0xFFD9BC91),
      secondary: Color(0xFFF1DEC1),
    ),
    'midnight': AurelThemeData(
      id: 'midnight',
      name: 'Midnight Silver',
      background: Color(0xFF080D18),
      surface: Color(0xFF151D2C),
      accent: Color(0xFFB7C9E8),
      secondary: Color(0xFFE0E9F7),
    ),
    'emerald': AurelThemeData(
      id: 'emerald',
      name: 'Emerald',
      background: Color(0xFF07120F),
      surface: Color(0xFF14231D),
      accent: Color(0xFF8BC6A5),
      secondary: Color(0xFFC9E8D6),
    ),
    'rose': AurelThemeData(
      id: 'rose',
      name: 'Rose Gold',
      background: Color(0xFF160B10),
      surface: Color(0xFF28151E),
      accent: Color(0xFFD99AA9),
      secondary: Color(0xFFF2D0D6),
    ),
    'ocean': AurelThemeData(
      id: 'ocean',
      name: 'Deep Ocean',
      background: Color(0xFF071116),
      surface: Color(0xFF12232B),
      accent: Color(0xFF72C5D2),
      secondary: Color(0xFFC3EDF0),
    ),
  };
}
