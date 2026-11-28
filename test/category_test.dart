import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:upispendtracker/categories/category.dart';
import 'package:upispendtracker/categories/category_store.dart';

void main() {
  test('defaults are Afsal\'s 11 in order', () {
    expect(kDefaultCategories.map((c) => c.name).toList(), [
      'Food & Groceries',
      'Transport',
      'Bills & Utilities',
      'Shopping',
      'Health',
      'Personal Care',
      'Entertainment & Subscriptions',
      'Education',
      'Family & Gifts',
      'Fees & Charges',
      'Miscellaneous',
    ]);
  });

  test('most used first, ties keep order, hidden left out', () {
    final list = [
      kDefaultCategories[0],
      kDefaultCategories[1].copyWith(uses: 5),
      kDefaultCategories[2].copyWith(hidden: true, uses: 9),
      kDefaultCategories[3].copyWith(uses: 5),
      kDefaultCategories[4],
    ];
    expect(sortedForPicker(list).map((c) => c.id), [
      'transport',
      'shopping',
      'food',
      'health',
    ]);
  });

  test('paginate in pages of 8 for the swipe view', () {
    final tiles = [...kDefaultCategories, null]; // + Add/Edit tile
    final pages = paginate(tiles, 8);
    expect(pages.length, 2);
    expect(pages[0].length, 8);
    expect(pages[1].last, isNull);
  });

  test('recordUse moves a category up and survives reload', () async {
    SharedPreferences.setMockInitialValues({});
    await CategoryStore.recordUse('misc');
    final all = await CategoryStore.load();
    expect(sortedForPicker(all).first.id, 'misc');
    final added = await CategoryStore.add('  Pets ');
    expect(added.last.name, 'Pets');
  });
}
