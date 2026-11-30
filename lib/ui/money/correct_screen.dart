import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../widgets/common.dart';
import '../pay/categorize.dart';
import '../widgets/tiles.dart';

/// Correct: type what the bank shows. A gap becomes Spent (an expense, an
/// investment, or money lent to someone, for payments made outside the
/// app), Received, or Just fix (not counted in Insights).
class CorrectScreen extends StatefulWidget {
  const CorrectScreen({super.key, this.initialPaise});

  /// Starts the field at this figure (a bank SMS balance to check).
  final int? initialPaise;

  @override
  State<CorrectScreen> createState() => _CorrectScreenState();
}

class _CorrectScreenState extends State<CorrectScreen> {
  late final TextEditingController _bank;
  int _mode = 0; // 0 = Spent/Received, 1 = Just fix
  Choice _choice = const Choice(categoryId: 'misc');
  bool _done = false;

  @override
  void initState() {
    super.initState();
    final b = AppScope.read(context).balance;
    _bank = TextEditingController(
      text: fieldFromPaise(widget.initialPaise ?? b),
    );
  }

  @override
  void dispose() {
    _bank.dispose();
    super.dispose();
  }

  Future<void> _apply(int target, int gap) async {
    if (gap == 0 || _done) return;
    setState(() => _done = true);
    final mode = _mode == 1
        ? CorrectMode.justFix
        : (gap < 0 ? CorrectMode.spent : CorrectMode.received);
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
    final typed = paiseFromField(_bank.text);
    // An empty field means no change. Keep paise the app already tracks.
    // Typing the same whole rupees as now is no change, even if the app's
    // figure has paise.
    final target = typed == null || typed == s.balance - s.balance % 100
        ? s.balance
        : typed;
    final gap = _done ? 0 : target - s.balance;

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
                    label: 'Bank balance',
                    controller: _bank,
                    placeholder: groupIndian(s.balance ~/ 100),
                    onChanged: (_) => setState(() {}),
                    trailing: gap == 0
                        ? null
                        : Text(
                            '${gap < 0 ? '−' : '+'}${inr(gap)}',
                            style: inter(
                              15,
                              w: FontWeight.w600,
                              c: gap < 0 ? pz.accentInk : pz.text,
                            ),
                          ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 550),
                    curve: pzEase,
                    alignment: Alignment.topCenter,
                    child: gap == 0
                        ? const SizedBox(width: double.infinity)
                        : Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: SlideSegment(
                              labels: [
                                gap < 0 ? 'Spent' : 'Received',
                                'Just fix',
                              ],
                              index: _mode,
                              onChanged: (i) => setState(() => _mode = i),
                            ),
                          ),
                  ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 550),
                    curve: pzEase,
                    alignment: Alignment.topCenter,
                    child: gap < 0 && _mode == 0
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
                    onPressed:
                        gap == 0 || (gap < 0 && _mode == 0 && !_choice.complete)
                        ? null
                        : () => _apply(target, gap),
                    child: Text(
                      gap == 0 ? 'Update' : 'Update to ${inr(target)}',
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
