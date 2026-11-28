import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:upispendtracker/categories/category_picker.dart';

void main() {
  testWidgets('first page shows 8, swipe reveals the rest and Add / Edit', (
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
    expect(find.text('Add / Edit'), findsNothing);
    await tester.tap(find.text('Transport'));
    expect(picked, 'transport');

    await tester.drag(find.byType(PageView), const Offset(-400, 0));
    await tester.pumpAndSettle();
    expect(find.text('Miscellaneous'), findsOneWidget);
    expect(find.text('Add / Edit'), findsOneWidget);

    await tester.tap(find.text('Add / Edit'));
    await tester.pumpAndSettle();
    expect(find.text('Categories'), findsOneWidget);
  });
}
