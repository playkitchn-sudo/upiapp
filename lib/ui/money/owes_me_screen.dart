import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../home/home_screen.dart';
import '../widgets/common.dart';

/// Owes me: total, one row per person; tapping shows their lent/repaid log.
/// Amounts fall through Add money → Repayment. No settle or remind buttons.
class OwesMeScreen extends StatefulWidget {
  const OwesMeScreen({super.key});

  @override
  State<OwesMeScreen> createState() => _OwesMeScreenState();
}

class _OwesMeScreenState extends State<OwesMeScreen> {
  String? _open;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final owed = s.owed;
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
                          'Owes me',
                          style: inter(15, w: FontWeight.w600, c: pz.text),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          inr(s.owedTotal),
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
                  if (people.isNotEmpty) const SizedBox(height: 14),
                  if (people.isNotEmpty)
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
              (t.kind == TxKind.lent || t.kind == TxKind.repayment),
        )
        .toList();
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
                        for (final t in log)
                          SizedBox(
                            height: 28,
                            child: Row(
                              children: [
                                Text(
                                  t.kind == TxKind.lent ? 'Lent' : 'Repaid',
                                  style: inter(13, c: pz.muted),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  dayLabel(t.at, s.now),
                                  style: inter(13, c: pz.muted),
                                ),
                                const Spacer(),
                                Text(
                                  '${t.kind == TxKind.repayment ? '−' : ''}${inr(t.amountPaise)}',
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
}
