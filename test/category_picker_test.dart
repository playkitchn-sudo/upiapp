import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:upispendtracker/categories/category_picker.dart';

void main() {
  testWidgets('scrolls vertically, stops anywhere, ends with Add / Edit', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await tester.binding.setSurfaceSize(const Size(360, 640));
    String? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: CategoryPicker(
              selectedId: null,
              onChanged: (id) => picked = id,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Food & Groceries'), findsOneWidget);
    expect(
      find.text('Add / Edit').hitTestable(),
      findsNothing,
    ); // below the fold
    await tester.tap(find.text('Transport'));
    expect(picked, 'transport');

    // A short drag leaves the grid part-way, not snapped to a row or page.
    final grid = find.byType(GridView);
    await tester.drag(grid, const Offset(0, -37));
    await tester.pumpAndSettle();
    final pos = tester.state<ScrollableState>(find.byType(Scrollable)).position;
    expect(pos.pixels, greaterThan(0));
    expect(pos.pixels, lessThan(pos.maxScrollExtent));
    expect(pos.pixels % 88, isNot(0)); // not a whole row

    await tester.drag(grid, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Miscellaneous').hitTestable(), findsOneWidget);
    expect(find.text('Add / Edit'), findsOneWidget);

    await tester.tap(find.text('Add / Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Categories'), findsOneWidget);
  });
}
