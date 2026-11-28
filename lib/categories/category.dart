/// Expense categories: defaults, ordering by use, and editing.
library;

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.icon,
    this.hidden = false,
    this.uses = 0,
    this.order = 0,
  });

  /// Stable id, never shown. Renaming keeps the id so history stays linked.
  final String id;
  final String name;

  /// Key into [kCategoryIcons].
  final String icon;
  final bool hidden;

  /// How many payments used this category. Drives "most used first".
  final int uses;

  /// Position in the default/user order, used to break ties in [uses].
  final int order;

  Category copyWith({
    String? name,
    String? icon,
    bool? hidden,
    int? uses,
    int? order,
  }) => Category(
    id: id,
    name: name ?? this.name,
    icon: icon ?? this.icon,
    hidden: hidden ?? this.hidden,
    uses: uses ?? this.uses,
    order: order ?? this.order,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'icon': icon,
    'hidden': hidden,
    'uses': uses,
    'order': order,
  };

  static Category fromJson(Map<String, dynamic> j) => Category(
    id: j['id'] as String,
    name: j['name'] as String,
    icon: (j['icon'] as String?) ?? 'misc',
    hidden: (j['hidden'] as bool?) ?? false,
    uses: (j['uses'] as int?) ?? 0,
    order: (j['order'] as int?) ?? 0,
  );
}

/// Afsal's starting set (Nov 28), in this order until usage takes over.
const List<Category> kDefaultCategories = [
  Category(id: 'food', name: 'Food & Groceries', icon: 'food', order: 0),
  Category(id: 'transport', name: 'Transport', icon: 'transport', order: 1),
  Category(id: 'bills', name: 'Bills & Utilities', icon: 'bills', order: 2),
  Category(id: 'shopping', name: 'Shopping', icon: 'shopping', order: 3),
  Category(id: 'health', name: 'Health', icon: 'health', order: 4),
  Category(id: 'personal', name: 'Personal Care', icon: 'personal', order: 5),
  Category(
    id: 'entertainment',
    name: 'Entertainment & Subscriptions',
    icon: 'entertainment',
    order: 6,
  ),
  Category(id: 'education', name: 'Education', icon: 'education', order: 7),
  Category(id: 'family', name: 'Family & Gifts', icon: 'family', order: 8),
  Category(id: 'fees', name: 'Fees & Charges', icon: 'fees', order: 9),
  Category(id: 'misc', name: 'Miscellaneous', icon: 'misc', order: 10),
];

/// Visible categories, most used first; ties keep the user's order.
List<Category> sortedForPicker(Iterable<Category> all) {
  final list = all.where((c) => !c.hidden).toList();
  list.sort((a, b) {
    final byUse = b.uses.compareTo(a.uses);
    return byUse != 0 ? byUse : a.order.compareTo(b.order);
  });
  return list;
}

/// Splits [items] into pages of [perPage] for the swipe view.
List<List<T>> paginate<T>(List<T> items, int perPage) {
  final pages = <List<T>>[];
  for (var i = 0; i < items.length; i += perPage) {
    pages.add(
      items.sublist(i, i + perPage > items.length ? items.length : i + perPage),
    );
  }
  return pages.isEmpty ? [<T>[]] : pages;
}
