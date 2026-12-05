import 'package:aurel/app/aurel_app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

void main() {
  testWidgets('AUREL home renders its brand and library entry points',
      (tester) async {
    await tester.pumpWidget(
      const ProviderScope(child: AurelApp()),
    );

    expect(find.text('AUREL'), findsOneWidget);
    expect(find.text('Your library'), findsOneWidget);
    expect(find.text('Songs'), findsOneWidget);
    expect(find.text('Playlists'), findsWidgets);
  });
}
