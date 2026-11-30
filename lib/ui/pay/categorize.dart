import 'package:material_ui/material_ui.dart';

import '../../contacts/contact_picker.dart';
import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../widgets/common.dart';
import '../widgets/tiles.dart';

/// The user's choice of what a payment was.
class Choice {
  const Choice({
    this.kind = TxKind.expense,
    this.categoryId,
    this.sub,
    this.personId,
  });
  final TxKind kind;
  final String? categoryId, sub, personId;

  Choice copyWith({
    TxKind? kind,
    String? categoryId,
    String? sub,
    String? personId,
  }) => Choice(
    kind: kind ?? this.kind,
    categoryId: categoryId ?? this.categoryId,
    sub: sub ?? this.sub,
    personId: personId ?? this.personId,
  );

  bool get complete => switch (kind) {
    TxKind.expense => categoryId != null,
    TxKind.investment => sub != null,
    TxKind.lent || TxKind.repaid => personId != null,
    _ => true,
  };
}

const _types = [TxKind.expense, TxKind.investment, TxKind.lent, TxKind.repaid];

/// Type buttons (Expense / Investment / Lent) and the tile grid under them,
/// with Add / Edit as the last tile, all on the same screen.
class CategorizeSection extends StatefulWidget {
  const CategorizeSection({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final Choice value;
  final ValueChanged<Choice> onChanged;

  @override
  State<CategorizeSection> createState() => _CategorizeSectionState();
}

class _CategorizeSectionState extends State<CategorizeSection> {
  bool _editing = false;
  bool _naming = false;
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  bool _saving = false;
  int _cascade = 0;

  @override
  void initState() {
    super.initState();
    // A typed name is kept as soon as the field loses focus (e.g. the user
    // moves on to the amount), not only on Done.
    _nameFocus.addListener(() {
      if (!_nameFocus.hasFocus && _naming && mounted) {
        _saveName(AppScope.read(context));
      }
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _saveName(AppState s) async {
    if (_saving) return;
    _saving = true;
    try {
      await _saveNameNow(s);
    } finally {
      _saving = false;
    }
  }

  Future<void> _saveNameNow(AppState s) async {
    final n = _name.text.trim();
    if (n.isEmpty) {
      if (mounted) setState(() => _naming = false);
      return;
    }
    final v = widget.value;
    switch (v.kind) {
      case TxKind.lent || TxKind.repaid:
        final p =
            s.people
                .where((x) => x.name.toLowerCase() == n.toLowerCase())
                .firstOrNull ??
            await s.addPerson(n);
        widget.onChanged(v.copyWith(personId: p.id));
      case TxKind.investment:
        final c = await s.addCategory(CatGroup.investment, n);
        widget.onChanged(v.copyWith(sub: c.id));
      default:
        final c = await s.addCategory(CatGroup.expense, n);
        widget.onChanged(v.copyWith(categoryId: c.id));
    }
    _name.clear();
    if (!mounted) return;
    setState(() {
      _naming = false;
      _editing = false;
    });
  }

  /// Lent: pick the person from the phone's contacts; if nothing is picked,
  /// type the name instead.
  Future<void> _addPerson(AppState s) async {
    final c = await ContactPicker.pick();
    if (!mounted) return;
    if (c == null) {
      setState(() => _naming = true);
      return;
    }
    final p = await s.personFromContact(c.name, phone: c.phone, vpa: c.vpa);
    widget.onChanged(widget.value.copyWith(personId: p.id));
    setState(() => _cascade++);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final v = widget.value;
    final owed = v.kind == TxKind.repaid ? s.owing : s.owed;

    late final List<TileItem> items;
    late final String? selected;
    late final String title;
    late final String newLabel;
    switch (v.kind) {
      case TxKind.investment:
        items = [
          for (final c in s.tiles(CatGroup.investment))
            TileItem(id: c.id, label: c.label, icon: c.icon),
        ];
        selected = v.sub;
        title = _editing ? 'Edit investment types' : 'Investment';
        newLabel = 'New type';
      case TxKind.lent || TxKind.repaid:
        items = [
          for (final p in [
            ...s.people,
          ]..sort((a, b) => (owed[b.id] ?? 0).compareTo(owed[a.id] ?? 0)))
            TileItem(
              id: p.id,
              label: p.name,
              initials: PzAvatar.initials(p.name),
              sub: owed[p.id] == null ? null : inr(owed[p.id]!),
            ),
        ];
        selected = v.personId;
        title = _editing ? 'Add person' : 'Person';
        newLabel = 'New person';
      default:
        items = [
          for (final c in s.tiles(CatGroup.expense))
            TileItem(id: c.id, label: c.label, icon: c.icon),
        ];
        selected = v.categoryId;
        title = _editing ? 'Edit categories' : 'Category';
        newLabel = 'New category';
    }

    void pick(String id) {
      switch (v.kind) {
        case TxKind.investment:
          widget.onChanged(v.copyWith(sub: id));
        case TxKind.lent || TxKind.repaid:
          widget.onChanged(v.copyWith(personId: id));
        default:
          widget.onChanged(v.copyWith(categoryId: id));
      }
    }

    final people = v.kind == TxKind.lent || v.kind == TxKind.repaid;
    final canRemove = !people;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SlideSegment(
          labels: const ['Expense', 'Investment', 'Lent', 'Repay'],
          index: _types.indexOf(v.kind).clamp(0, 3),
          onChanged: (i) {
            if (_types[i] == v.kind) return;
            setState(() {
              _editing = false;
              _naming = false;
              _cascade++;
            });
            widget.onChanged(v.copyWith(kind: _types[i]));
          },
        ),
        const SizedBox(height: 12),
        PzCard(
          padding: const EdgeInsets.fromLTRB(4, 12, 4, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: SizedBox(
                  height: 28,
                  child: Row(
                    children: [
                      Expanded(
                        child: _naming
                            ? TextField(
                                // keyboard must not learn payees, names or notes
                                enableIMEPersonalizedLearning: false,
                                enableSuggestions: false,
                                autocorrect: false,
                                controller: _name,
                                focusNode: _nameFocus,
                                autofocus: true,
                                maxLength: 30,
                                textCapitalization: TextCapitalization.words,
                                style: inter(
                                  14,
                                  w: FontWeight.w600,
                                  c: pz.text,
                                ),
                                onSubmitted: (_) => _saveName(s),
                                decoration: InputDecoration(
                                  isCollapsed: true,
                                  border: InputBorder.none,
                                  counterText: '',
                                  hintText: newLabel,
                                  hintStyle: inter(14, c: pz.muted),
                                ),
                              )
                            : PzLabel(title),
                      ),
                      if (_editing || _naming)
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 28),
                          ),
                          onPressed: () => _naming
                              ? _saveName(s)
                              : setState(() {
                                  _editing = false;
                                  _cascade++;
                                }),
                          child: Text(
                            'Done',
                            style: inter(
                              13,
                              w: FontWeight.w600,
                              c: pz.accentInk,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              TileGrid(
                cascadeKey: '${v.kind.name}-$_cascade-$_editing',
                items: items,
                selectedId: selected,
                editing: _editing && canRemove,
                onPick: pick,
                onRemove: (id) {
                  final c = s.category(id);
                  if (c != null) s.hideCategory(c);
                },
                trailing: _editing || (people && items.isEmpty)
                    ? AddTile(
                        label: newLabel,
                        onTap: () => people
                            ? _addPerson(s)
                            : setState(() => _naming = true),
                      )
                    : AddTile(
                        label: 'Add / Edit',
                        onTap: () => people
                            ? _addPerson(s)
                            : setState(() {
                                _editing = true;
                                _cascade++;
                              }),
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
