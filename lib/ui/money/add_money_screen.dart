import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../widgets/common.dart';
import '../widgets/icons.dart';
import '../widgets/tiles.dart';

/// Add money: Salary / Received / Cash / Repayment. The balance rolls up.
class AddMoneyScreen extends StatefulWidget {
  const AddMoneyScreen({super.key});

  @override
  State<AddMoneyScreen> createState() => _AddMoneyScreenState();
}

class _AddMoneyScreenState extends State<AddMoneyScreen> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  String _src = 'salary';
  String? _person;
  bool _done = false;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final s = AppScope.read(context);
    final p = paiseFromField(_amount.text);
    if (p == null || _done) return;
    if (_src == 'repay' && _person == null) return;
    setState(() => _done = true);
    await s.addMoney(
      p,
      from: switch (_src) {
        'salary' => InSource.salary,
        'cash' => InSource.cash,
        _ => InSource.received,
      },
      repaidBy: _src == 'repay' ? _person : null,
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
    final debtors = s.peopleSorted
        .where((x) => owed.containsKey(x.id))
        .toList();
    final ready =
        p != null && p > 0 && !_done && (_src != 'repay' || _person != null);
    const sources = [
      TileItem(id: 'salary', label: 'Salary', icon: PzIcons.salary),
      TileItem(id: 'received', label: 'Received', icon: PzIcons.received),
      TileItem(id: 'cash', label: 'Cash', icon: PzIcons.cash),
      TileItem(id: 'repay', label: 'Repayment', icon: PzIcons.repay),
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
                          onPick: (id) => setState(() => _src = id),
                          scrollable: false,
                        ),
                        AnimatedSize(
                          duration: const Duration(milliseconds: 550),
                          curve: pzEase,
                          alignment: Alignment.topCenter,
                          child: _src == 'repay' && debtors.isNotEmpty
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
                                          sub: inr(owed[d.id]!),
                                        ),
                                    ],
                                    selectedId: _person,
                                    onPick: (id) =>
                                        setState(() => _person = id),
                                    scrollable: false,
                                  ),
                                )
                              : const SizedBox(width: double.infinity),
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
