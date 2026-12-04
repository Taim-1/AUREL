import 'package:flutter_test/flutter_test.dart';
import 'package:aurel/theme/aurel_theme.dart';

void main() {
  test('includes the approved default and optional palettes', () {
    expect(AurelThemeData.presets['champagne']?.name, 'Champagne Noir');
    expect(AurelThemeData.presets.length, greaterThanOrEqualTo(5));
  });
}
