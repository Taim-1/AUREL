import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:aurel/theme/aurel_theme.dart';

void main() {
  test('includes the approved default and optional palettes', () {
    expect(AurelThemeData.presets['champagne']?.name, 'Champagne Noir');
    expect(AurelThemeData.presets.length, greaterThanOrEqualTo(5));
  });
  test('wallpaper palette keeps surfaces dark and accents readable', () {
    final value = AurelThemeData.fromWallpaper(dominant: const Color(0xFFFFD700), accent: const Color(0xFF202020), secondary: const Color(0xFF303030));
    expect(value.id, 'custom');
    expect(value.background.computeLuminance(), lessThan(0.20));
    expect(value.surface.computeLuminance(), lessThan(0.35));
    expect(value.accent.computeLuminance(), greaterThan(0.30));
    expect(value.secondary.computeLuminance(), greaterThan(0.30));
  });
  test('different wallpaper hues produce different palettes', () {
    final blue = AurelThemeData.fromWallpaper(dominant: const Color(0xFF164A82), accent: const Color(0xFF4C9FE8), secondary: const Color(0xFF9BC9EE));
    final red = AurelThemeData.fromWallpaper(dominant: const Color(0xFF7A1E2B), accent: const Color(0xFFE05A68), secondary: const Color(0xFFF0A0A7));
    expect(blue.background, isNot(red.background));
    expect(blue.accent, isNot(red.accent));
  });
}
