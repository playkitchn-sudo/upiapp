import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../widgets/common.dart';
import 'categorize.dart';

/// Edit payment: the Pay screen without paying. Changes save as you tap and
/// update what the app remembers for this payee.
class EditPaymentScreen extends StatefulWidget {
  const EditPaymentScreen({super.key, required this.txn});
  final Txn txn;

  @override
  State<EditPaymentScreen> createState() => _EditPaymentScreenState();
}

class _EditPaymentScreenState extends State<EditPaymentScreen> {
  late final _note = TextEditingController(text: widget.txn.note ?? '');
  late Choice _choice = Choice(
    kind: widget.txn.kind,
    categoryId: widget.txn.categoryId ?? 'misc',
    sub: widget.txn.sub,
    personId: widget.txn.personId,
  );

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  void _change(Choice c) {
    setState(() => _choice = c);
    if (c.complete) {
      AppScope.read(context).updatePayment(
        widget.txn,
        kind: c.kind,
        categoryId: c.categoryId,
        sub: c.sub,
        personId: c.personId,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final t = widget.txn;
    final name = t.payeeName ?? t.payeeVpa ?? '';
    final editableKind =
        t.kind == TxKind.expense ||
        t.kind == TxKind.investment ||
        t.kind == TxKind.lent ||
        t.kind == TxKind.repaid;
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
                  PzCard(
                    padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
                    child: Row(
                      children: [
                        PzAvatar(
                          name.isEmpty ? '?' : name,
                          size: 44,
                          ring: true,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: inter(
                                  16,
                                  w: FontWeight.w600,
                                  c: pz.text,
                                ),
                              ),
                              if (t.payeeVpa != null)
                                Text(
                                  t.payeeVpa!,
                                  style: inter(13, c: pz.muted),
                                ),
                            ],
                          ),
                        ),
                        Text(
                          inr(t.amountPaise),
                          style: inter(
                            30,
                            w: FontWeight.w600,
                            c: pz.text,
                            ls: -0.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (editableKind)
                    CategorizeSection(value: _choice, onChanged: _change),
                  const SizedBox(height: 12),
                  NoteField(
                    controller: _note,
                    onChanged: (v) => s.updatePayment(t, note: v),
                  ),
                  const SizedBox(height: 20),
                  PzPrimaryButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Done'),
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
