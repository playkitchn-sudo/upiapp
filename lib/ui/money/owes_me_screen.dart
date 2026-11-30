import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../home/home_screen.dart';
import '../../contacts/contact_picker.dart';
import '../widgets/common.dart';
import '../widgets/tiles.dart';

/// Owes me: total, one row per person; tapping shows their lent/repaid log.
/// Add / Edit lets you enter what each person already owed from before
/// Pause (an old loan, or work done for them), without touching the
/// balance, and add a new person.
class OwesMeScreen extends StatefulWidget {
  const OwesMeScreen({super.key, this.iOwe = false});

  /// The same screen for money I owe others (borrowed, repaid).
  final bool iOwe;

  @override
  State<OwesMeScreen> createState() => _OwesMeScreenState();
}

class _OwesMeScreenState extends State<OwesMeScreen> {
  String? _open;
  bool _edit = false;
  bool _naming = false;
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  int _before(AppState s, String id) =>
      widget.iOwe ? s.oweBefore(id) : s.owedBefore(id);

  Future<void> _newPerson(AppState s) async {
    final c = await ContactPicker.pick();
    if (!mounted) return;
    if (c == null) {
      setState(() => _naming = true);
      return;
    }
    await s.personFromContact(c.name, phone: c.phone, vpa: c.vpa);
  }

  Future<void> _saveName(AppState s) async {
    final n = _name.text.trim();
    if (n.isNotEmpty) await s.personFromContact(n);
    _name.clear();
    if (mounted) setState(() => _naming = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final owed = widget.iOwe ? s.owing : s.owed;
    final people = s.peopleSorted.where((p) => owed.containsKey(p.id)).toList();

    return Scaffold(
      backgroundColor: pz.ground,
      body: Column(
        children: [
          PzHeader(
            balance: s.balance,
            leading: const PzBackRow(),
            onBalanceTap: () => HomeScreen.openCorrect(context),
          ),
          Expanded(
            child: PzRise(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  PzCard(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.iOwe ? 'I owe' : 'Owes me',
                          style: inter(15, w: FontWeight.w600, c: pz.text),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          inr(owed.values.fold(0, (a, b) => a + b)),
                          style: inter(
                            32,
                            w: FontWeight.w600,
                            c: pz.text,
                            h: 38,
                            ls: -0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_edit) ...[
                    const SizedBox(height: 14),
                    _editCard(s, pz),
                  ] else if (people.isNotEmpty)
                    const SizedBox(height: 14),
                  if (!_edit && people.isNotEmpty)
                    PzCard(
                      child: Column(
                        children: [
                          for (var i = 0; i < people.length; i++)
                            _person(
                              s,
                              pz,
                              people[i],
                              owed[people[i].id]!,
                              i == 0,
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton(
                      onPressed: () async {
                        if (_naming) await _saveName(s);
                        setState(() {
                          _edit = !_edit;
                          _open = null;
                        });
                      },
                      child: Text(
                        _edit ? 'Done' : 'Add / Edit',
                        style: inter(15, w: FontWeight.w600, c: pz.accentInk),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _person(AppState s, Pz pz, Person p, int amount, bool first) {
    final open = _open == p.id;
    final log = s.txns
        .where(
          (t) =>
              t.ok &&
              t.personId == p.id &&
              (widget.iOwe
                  ? t.kind == TxKind.borrowed || t.kind == TxKind.repaid
                  : t.kind == TxKind.lent || t.kind == TxKind.repayment),
        )
        .toList();
    final before = _before(s, p.id);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        color: open ? pz.rowOpen : Colors.transparent,
        border: first ? null : Border(top: BorderSide(color: pz.line)),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _open = open ? null : p.id),
            child: SizedBox(
              height: 64,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    PzAvatar(p.name, size: 40, ring: true),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        p.name,
                        style: inter(15, w: FontWeight.w600, c: pz.text),
                      ),
                    ),
                    Text(
                      inr(amount),
                      style: inter(15, w: FontWeight.w600, c: pz.text),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 500),
            curve: pzEase,
            alignment: Alignment.topCenter,
            child: !open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(68, 0, 16, 12),
                    child: Column(
                      children: [
                        if (before > 0)
                          SizedBox(
                            height: 28,
                            child: Row(
                              children: [
                                Text('Earlier', style: inter(13, c: pz.muted)),
                                const Spacer(),
                                Text(
                                  inr(before),
                                  style: inter(
                                    13,
                                    w: FontWeight.w600,
                                    c: pz.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        for (final t in log)
                          SizedBox(
                            height: 28,
                            child: Row(
                              children: [
                                Text(switch (t.kind) {
                                  TxKind.lent => 'Lent',
                                  TxKind.borrowed => 'Borrowed',
                                  _ => 'Repaid',
                                }, style: inter(13, c: pz.muted)),
                                const SizedBox(width: 8),
                                Text(
                                  dayLabel(t.at, s.now),
                                  style: inter(13, c: pz.muted),
                                ),
                                const Spacer(),
                                Text(
                                  '${t.kind == TxKind.repayment || t.kind == TxKind.repaid ? '−' : ''}${inr(t.amountPaise)}',
                                  style: inter(
                                    13,
                                    w: FontWeight.w600,
                                    c: pz.text,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// Everyone, each with what they owed from before Pause; then New person.
  Widget _editCard(AppState s, Pz pz) {
    final all = [...s.people]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return PzCard(
      key: const ValueKey('owed-edit'),
      child: Column(
        children: [
          for (var i = 0; i < all.length; i++)
            Container(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                border: i == 0 ? null : Border(top: BorderSide(color: pz.line)),
              ),
              child: Row(
                children: [
                  PzAvatar(all[i].name, size: 40, ring: true),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      all[i].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: inter(15, w: FontWeight.w600, c: pz.text),
                    ),
                  ),
                  SizedBox(
                    width: 140,
                    child: PzInlineAmount(
                      key: ValueKey('owed-${all[i].id}'),
                      paise: _before(s, all[i].id),
                      onChanged: (v) => widget.iOwe
                          ? s.setOweBefore(all[i].id, v)
                          : s.setOwedBefore(all[i].id, v),
                    ),
                  ),
                ],
              ),
            ),
          Container(
            decoration: BoxDecoration(
              border: all.isEmpty
                  ? null
                  : Border(top: BorderSide(color: pz.line)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: _naming
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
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
                      decoration: InputDecoration(
                        isDense: true,
                        counterText: '',
                        hintText: 'New person',
                        hintStyle: inter(15, c: pz.muted),
                        border: InputBorder.none,
                      ),
                    ),
                  )
                : Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: 90,
                      child: AddTile(
                        label: 'New person',
                        onTap: () => _newPerson(s),
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
