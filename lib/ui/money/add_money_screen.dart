import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../contacts/contact_picker.dart';
import '../widgets/common.dart';
import '../widgets/icons.dart';
import '../widgets/tiles.dart';

/// Add money: Salary / Received / Cash deposit / Repayment / Borrowed. The
/// balance rolls up. Borrowed adds to what I owe that person.
class AddMoneyScreen extends StatefulWidget {
  const AddMoneyScreen({super.key, this.receivedPaise});

  /// Money a bank SMS shows came in: opens as Received with it filled in.
  final int? receivedPaise;

  @override
  State<AddMoneyScreen> createState() => _AddMoneyScreenState();
}

class _AddMoneyScreenState extends State<AddMoneyScreen> {
  late final _amount = TextEditingController(
    text: widget.receivedPaise == null
        ? ''
        : fieldFromPaise(widget.receivedPaise!),
  );
  final _note = TextEditingController();
  late String _src = widget.receivedPaise == null ? 'salary' : 'received';
  String? _person;
  bool _done = false;
  bool _naming = false;
  final _name = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _name.dispose();
    super.dispose();
  }

  /// Borrowed from someone new: the contact picker, or typing the name.
  Future<void> _newPerson(AppState s) async {
    final c = await ContactPicker.pick();
    if (!mounted) return;
    if (c != null) {
      final p = await s.personFromContact(c.name, phone: c.phone, vpa: c.vpa);
      setState(() => _person = p.id);
      return;
    }
    setState(() => _naming = true);
  }

  Future<void> _saveName(AppState s) async {
    final n = _name.text.trim();
    _name.clear();
    if (n.isEmpty) return setState(() => _naming = false);
    final p = await s.personFromContact(n);
    if (mounted) {
      setState(() {
        _person = p.id;
        _naming = false;
      });
    }
  }

  Future<void> _add() async {
    final s = AppScope.read(context);
    final p = paiseFromField(_amount.text);
    if (p == null || _done) return;
    if ((_src == 'repay' || _src == 'borrow') && _person == null) return;
    setState(() => _done = true);
    await s.addMoney(
      p,
      from: switch (_src) {
        'salary' => InSource.salary,
        'cash' => InSource.cash,
        _ => InSource.received,
      },
      repaidBy: _src == 'repay' ? _person : null,
      borrowedFrom: _src == 'borrow' ? _person : null,
      note: _note.text,
    );
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final p = paiseFromField(_amount.text);
    final owed = s.owed;
    final owing = s.owing;
    final borrow = _src == 'borrow';
    final debtors = borrow
        ? ([...s.people]
            ..sort((a, b) => (owing[b.id] ?? 0).compareTo(owing[a.id] ?? 0)))
        : s.peopleSorted.where((x) => owed.containsKey(x.id)).toList();
    final shown = borrow ? owing : owed;
    final needsPerson = _src == 'repay' || borrow;
    final ready =
        p != null && p > 0 && !_done && (!needsPerson || _person != null);
    const sources = [
      TileItem(id: 'salary', label: 'Salary', icon: PzIcons.salary),
      TileItem(id: 'received', label: 'Received', icon: PzIcons.received),
      TileItem(id: 'cash', label: 'Cash deposit', icon: PzIcons.cash),
      TileItem(id: 'repay', label: 'Repayment', icon: PzIcons.repay),
      TileItem(id: 'borrow', label: 'Borrowed', icon: PzIcons.borrow),
    ];
    return Scaffold(
      backgroundColor: pz.ground,
      body: Column(
        children: [
          PzHeader(balance: s.balance, leading: const PzBackRow()),
          Expanded(
            child: PzRise(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                children: [
                  AmountCard(
                    label: 'Amount',
                    controller: _amount,
                    autofocus: true,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  PzCard(
                    padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const PzLabel(
                          'From',
                          padding: EdgeInsets.symmetric(horizontal: 4),
                        ),
                        const SizedBox(height: 8),
                        TileGrid(
                          items: sources,
                          selectedId: _src,
                          onPick: (id) => setState(() {
                            if (id != _src) _person = null;
                            _src = id;
                          }),
                          scrollable: false,
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 550),
                          curve: pzEase,
                          alignment: Alignment.topCenter,
                          child: needsPerson && (debtors.isNotEmpty || borrow)
                              ? Container(
                                  margin: const EdgeInsets.only(top: 6),
                                  decoration: BoxDecoration(
                                    border: Border(
                                      top: BorderSide(color: pz.line),
                                    ),
                                  ),
                                  child: TileGrid(
                                    items: [
                                      for (final d in debtors)
                                        TileItem(
                                          id: d.id,
                                          label: d.name,
                                          initials: PzAvatar.initials(d.name),
                                          sub: shown[d.id] == null
                                              ? null
                                              : inr(shown[d.id]!),
                                        ),
                                    ],
                                    trailing: borrow
                                        ? AddTile(
                                            label: 'New person',
                                            onTap: () => _newPerson(s),
                                          )
                                        : null,
                                    selectedId: _person,
                                    onPick: (id) =>
                                        setState(() => _person = id),
                                    scrollable: false,
                                  ),
                                )
                              : const SizedBox(width: double.infinity),
                        ),
                        if (_naming && borrow)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
                            child: TextField(
                              // keyboard must not learn payees, names or notes
                              enableIMEPersonalizedLearning: false,
                              enableSuggestions: false,
                              autocorrect: false,
                              controller: _name,
                              autofocus: true,
                              maxLength: 30,
                              textCapitalization: TextCapitalization.words,
                              style: inter(15, w: FontWeight.w600, c: pz.text),
                              onSubmitted: (_) => _saveName(s),
                              onTapOutside: (_) => _saveName(s),
                              decoration: InputDecoration(
                                isDense: true,
                                counterText: '',
                                hintText: 'New person',
                                hintStyle: inter(15, c: pz.muted),
                                border: InputBorder.none,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  NoteField(controller: _note),
                  const SizedBox(height: 20),
                  PzPrimaryButton(
                    onPressed: ready ? _add : null,
                    child: Text(p == null || p == 0 ? 'Add' : 'Add ${inr(p)}'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
