import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'category.dart';

/// Keeps categories on the phone. Moves into the app database in v1.
class CategoryStore {
  static const _key = 'categories_v1';

  static Future<List<Category>> load() async {
    final p = await SharedPreferences.getInstance();
    final s = p.getString(_key);
    if (s == null) return List.of(kDefaultCategories);
    final list = (jsonDecode(s) as List)
        .map((e) => Category.fromJson(e as Map<String, dynamic>))
        .toList();
    return list;
  }

  static Future<void> save(List<Category> all) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, jsonEncode(all.map((c) => c.toJson()).toList()));
  }

  /// Counts one payment against [id], so it rises in the picker.
  static Future<void> recordUse(String id) async {
    final all = await load();
    await save([
      for (final c in all) c.id == id ? c.copyWith(uses: c.uses + 1) : c,
    ]);
  }

  static Future<List<Category>> add(String name) async {
    final all = await load();
    final trimmed = name.trim();
    final id = 'c${DateTime.now().microsecondsSinceEpoch}';
    final next = all.isEmpty
        ? 0
        : all.map((c) => c.order).reduce((a, b) => a > b ? a : b) + 1;
    final updated = [
      ...all,
      Category(id: id, name: trimmed, icon: 'custom', order: next),
    ];
    await save(updated);
    return updated;
  }
}
