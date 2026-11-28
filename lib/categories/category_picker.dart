import 'package:material_ui/material_ui.dart';

import 'category.dart';
import 'category_store.dart';

const Map<String, IconData> kCategoryIcons = {
  'food': Icons.restaurant,
  'transport': Icons.directions_bus,
  'bills': Icons.receipt_long,
  'shopping': Icons.shopping_bag,
  'health': Icons.local_hospital,
  'personal': Icons.spa,
  'entertainment': Icons.movie,
  'education': Icons.school,
  'family': Icons.card_giftcard,
  'fees': Icons.account_balance,
  'misc': Icons.more_horiz,
  'custom': Icons.label,
};

/// A vertically scrolling 4-column grid of category tiles. Most used come
/// first; the last tile is a single "Add / Edit" button that edits the list.
class CategoryPicker extends StatefulWidget {
  const CategoryPicker({
    super.key,
    required this.selectedId,
    required this.onChanged,
  });

  final String? selectedId;
  final ValueChanged<String> onChanged;

  /// Two rows of tiles plus a peek of the third, so it reads as scrollable.
  static const double visibleHeight = 200;

  @override
  State<CategoryPicker> createState() => _CategoryPickerState();
}

class _CategoryPickerState extends State<CategoryPicker> {
  List<Category> _all = const [];

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final all = await CategoryStore.load();
    if (mounted) setState(() => _all = all);
  }

  Future<void> _edit() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _EditCategoriesSheet(),
    );
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    // null marks the Add / Edit tile at the very end.
    final tiles = <Category?>[...sortedForPicker(_all), null];
    // About two rows show; the rest scroll vertically and stop anywhere.
    return SizedBox(
      height: CategoryPicker.visibleHeight,
      child: GridView.builder(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 4,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 0.95,
        ),
        itemCount: tiles.length,
        itemBuilder: (context, i) {
          final c = tiles[i];
          return c == null
              ? _Tile(
                  icon: Icons.edit,
                  label: 'Add / Edit',
                  selected: false,
                  onTap: _edit,
                )
              : _Tile(
                  icon: kCategoryIcons[c.icon] ?? Icons.label,
                  label: c.name,
                  selected: c.id == widget.selectedId,
                  onTap: () => widget.onChanged(c.id),
                );
        },
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: selected ? cs.primaryContainer : cs.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: selected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
              ),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  color: selected ? cs.onPrimaryContainer : cs.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Add, rename, hide/show and reorder categories.
class _EditCategoriesSheet extends StatefulWidget {
  const _EditCategoriesSheet();

  @override
  State<_EditCategoriesSheet> createState() => _EditCategoriesSheetState();
}

class _EditCategoriesSheetState extends State<_EditCategoriesSheet> {
  List<Category> _all = const [];

  @override
  void initState() {
    super.initState();
    CategoryStore.load().then((all) {
      all.sort((a, b) => a.order.compareTo(b.order));
      if (mounted) setState(() => _all = all);
    });
  }

  Future<void> _save(List<Category> next) async {
    final renumbered = [
      for (var i = 0; i < next.length; i++) next[i].copyWith(order: i),
    ];
    setState(() => _all = renumbered);
    await CategoryStore.save(renumbered);
  }

  Future<String?> _askName(String title, [String initial = '']) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 30,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  bool _nameTaken(String name, [String? exceptId]) => _all.any(
    (c) =>
        c.id != exceptId && c.name.toLowerCase() == name.trim().toLowerCase(),
  );

  Future<void> _add() async {
    final name = await _askName('New category');
    if (name == null || name.trim().isEmpty || _nameTaken(name)) return;
    final updated = await CategoryStore.add(name);
    if (mounted) {
      setState(
        () => _all = updated..sort((a, b) => a.order.compareTo(b.order)),
      );
    }
  }

  Future<void> _rename(Category c) async {
    final name = await _askName('Rename category', c.name);
    if (name == null || name.trim().isEmpty || _nameTaken(name, c.id)) return;
    await _save([
      for (final x in _all) x.id == c.id ? x.copyWith(name: name.trim()) : x,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _all.where((c) => !c.hidden).length;
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.75,
        child: Column(
          children: [
            ListTile(
              title: Text(
                'Categories',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              trailing: FilledButton.icon(
                onPressed: _add,
                icon: const Icon(Icons.add),
                label: const Text('Add'),
              ),
            ),
            Expanded(
              child: ReorderableListView(
                onReorderItem: (from, to) {
                  final list = List.of(_all);
                  list.insert(to, list.removeAt(from));
                  _save(list);
                },
                children: [
                  for (final c in _all)
                    ListTile(
                      key: ValueKey(c.id),
                      leading: Icon(kCategoryIcons[c.icon] ?? Icons.label),
                      title: Text(
                        c.name,
                        style: c.hidden
                            ? const TextStyle(
                                decoration: TextDecoration.lineThrough,
                              )
                            : null,
                      ),
                      onTap: () => _rename(c),
                      trailing: IconButton(
                        tooltip: c.hidden ? 'Show' : 'Hide',
                        icon: Icon(
                          c.hidden ? Icons.visibility_off : Icons.visibility,
                        ),
                        // Keep at least one category visible.
                        onPressed: !c.hidden && visible <= 1
                            ? null
                            : () => _save([
                                for (final x in _all)
                                  x.id == c.id
                                      ? x.copyWith(hidden: !x.hidden)
                                      : x,
                              ]),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
