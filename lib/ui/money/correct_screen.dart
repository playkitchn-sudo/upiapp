import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../widgets/common.dart';
import '../pay/categorize.dart';
import '../widgets/tiles.dart';

/// Correct: type an amount the bank balance moved outside Pause. Spent
/// (an expense, an investment, money lent or repaid, with the categories
/// always shown), Cash (withdrawn; counted as spent, category Cash) and
/// Just fix take it off;
/// Received adds it. The balance
/// itself is never typed (Afsal, Dec 1).
class CorrectScreen extends StatefulWidget {
  const CorrectScreen({super.key, this.initialPaise});

  /// A bank balance to check (from an SMS): a higher one opens as Received
  /// with the difference filled in.
  final int? initialPaise;

  @override
  State<CorrectScreen> createState() => _CorrectScreenState();
}

class _CorrectScreenState extends State<CorrectScreen> {
  final _amount = TextEditingController();
  int _mode = 0; // 0 = Spent, 1 = Received, 2 = Cash, 3 = Just fix
  Choice _choice = const Choice(categoryId: 'misc');
  bool _done = false;

  @override
  void initState() {
    super.initState();
    final b = AppScope.read(context).balance;
    final i = widget.initialPaise;
    if (i != null && i != b) {
      _mode = i > b ? 1 : 0;
      _amount.text = fieldFromPaise((i - b).abs());
    }
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _apply(int target) async {
    if (_done) return;
    setState(() => _done = true);
    final mode = switch (_mode) {
      0 => CorrectMode.spent,
      1 => CorrectMode.received,
      2 => CorrectMode.cash,
      _ => CorrectMode.justFix,
    };
    await AppScope.read(context).correctBalance(
      target,
      mode,
      spentAs: _choice.kind,
      categoryId: _choice.categoryId,
      sub: _choice.sub,
      personId: _choice.personId,
    );
    await Future<void>.delayed(const Duration(milliseconds: 1000));
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final amt = paiseFromField(_amount.text);
    final target = amt == null || amt <= 0
        ? null
        : (_mode == 1 ? s.balance + amt : s.balance - amt);
    final ready = !_done && target != null && (_mode != 0 || _choice.complete);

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
                    autofocus: widget.initialPaise == null,
                    onChanged: (_) => setState(() {}),
                  ),
                  const SizedBox(height: 12),
                  SlideSegment(
                    labels: const ['Spent', 'Received', 'Cash', 'Just fix'],
                    index: _mode,
                    onChanged: (i) => setState(() => _mode = i),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 550),
                    curve: pzEase,
                    alignment: Alignment.topCenter,
                    child: _mode == 0
                        ? Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: CategorizeSection(
                              value: _choice,
                              onChanged: (c) => setState(() => _choice = c),
                            ),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                  const SizedBox(height: 20),
                  PzPrimaryButton(
                    onPressed: ready ? () => _apply(target) : null,
                    child: Text(
                      target == null ? 'Update' : 'Update to ${inr(target)}',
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
