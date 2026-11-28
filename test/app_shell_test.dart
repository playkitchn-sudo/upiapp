import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:upispendtracker/shell/app_shell.dart';

void main() {
  testWidgets('History left, Scan centre, Insights right; nothing else', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(360, 720));
    await tester.pumpWidget(const MaterialApp(home: AppShell()));
    await tester.pumpAndSettle();

    final history = tester.getCenter(find.byKey(const ValueKey('tab-history')));
    final scan = tester.getCenter(find.byKey(const ValueKey('scan')));
    final insights = tester.getCenter(
      find.byKey(const ValueKey('tab-insights')),
    );
    expect(history.dx, lessThan(scan.dx));
    expect(scan.dx, closeTo(180, 1));
    expect(insights.dx, greaterThan(scan.dx));
    expect(find.text('More'), findsNothing);
    expect(find.byType(BottomAppBar), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tab-history')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'History'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tab-insights')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'Insights'), findsOneWidget);

    // Tapping the open tab again goes back to Home.
    await tester.tap(find.byKey(const ValueKey('tab-insights')));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(AppBar, 'UPI Spend Tracker'), findsOneWidget);
  });
}
