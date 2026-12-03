import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:upispendtracker/theme/tokens.dart';
import 'package:upispendtracker/ui/widgets/intro_coin.dart';

void main() {
  for (final pz in [Pz.light, Pz.dark]) {
    testWidgets(
      'coin opening runs and ends (${pz == Pz.light ? 'light' : 'dark'})',
      (t) async {
        var done = false;
        await t.pumpWidget(
          MaterialApp(
            theme: pzTheme(pz == Pz.light ? Brightness.light : Brightness.dark),
            home: Scaffold(
              body: IntroCoin(navHeight: 80, onDone: () => done = true),
            ),
          ),
        );
        expect(find.byKey(const ValueKey('intro-coin')), findsOneWidget);
        await t.pump(const Duration(milliseconds: 1000));
        expect(done, isFalse);
        await t.pump(const Duration(milliseconds: 1100));
        expect(done, isTrue);
      },
    );
  }
}
