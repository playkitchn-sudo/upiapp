import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../home/home_screen.dart';
import '../widgets/common.dart';
import '../widgets/icons.dart';
import '../widgets/tiles.dart';

const kAccountTypes = ['Savings', 'Current', 'Salary', 'NRE', 'NRO'];

/// My accounts: every bank account with its balance and a total. Tapping
/// an account chooses it: the header shows its balance and payments come
/// from it. Add / Edit works like Fixed: rows open inline forms, and a new
/// account has its own card with one Add.
class AccountsScreen extends StatefulWidget {
  const AccountsScreen({super.key});

  @override
  State<AccountsScreen> createState() => _AccountsScreenState();
}

class _AccountsScreenState extends State<AccountsScreen> {
  bool _edit = false;
  String? _open;
  final _new = AccountDraft();
  int _formKey = 0;

  Future<void> _saveNew(AppState s) async {
    await s.addAccount(_new.name, _new.type, _new.balancePaise!);
    _new.clear();
    _formKey++;
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final hidden = s.hideBalance;
    String money(int p) => hidden ? '₹ ******' : inr(p);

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
                          'All accounts',
                          style: inter(15, w: FontWeight.w600, c: pz.text),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          money(s.accountsTotal),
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
                  const SizedBox(height: 14),
                  PzCard(
                    child: Column(
                      children: [
                        for (var i = 0; i < s.accounts.length; i++)
                          _edit
                              ? _editRow(s, pz, s.accounts[i], i == 0)
                              : _viewRow(s, pz, s.accounts[i], i == 0, money),
                      ],
                    ),
                  ),
                  if (_edit) ...[const SizedBox(height: 20), _addCard(s)],
                  const SizedBox(height: 12),
                  Center(
                    child: TextButton(
                      onPressed: () async {
                        if (_edit && _new.valid) await _saveNew(s);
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

  /// The chosen account has the gold tick; tapping another chooses it.
  Widget _viewRow(
    AppState s,
    Pz pz,
    BankAccount a,
    bool first,
    String Function(int) money,
  ) {
    final chosen = a.id == s.accountId;
    return InkWell(
      key: ValueKey('account-${a.id}'),
      onTap: chosen ? null : () => s.chooseAccount(a.id),
      child: Container(
        height: 64,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          border: first ? null : Border(top: BorderSide(color: pz.line)),
        ),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: chosen ? pz.gold : Colors.transparent,
                border: chosen ? null : Border.all(color: pz.muted, width: 1.5),
              ),
              alignment: Alignment.center,
              child: chosen
                  ? const PzIcon(
                      PzIcons.check,
                      size: 14,
                      color: Colors.white,
                      stroke: 2.4,
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: inter(15, w: FontWeight.w600, c: pz.text),
                  ),
                  if (a.type != null)
                    Text(a.type!, style: inter(12, c: pz.muted)),
                ],
              ),
            ),
            Text(
              money(s.balanceOf(a.id)),
              style: inter(15, w: FontWeight.w600, c: pz.text),
            ),
          ],
        ),
      ),
    );
  }

  Widget _editRow(AppState s, Pz pz, BankAccount a, bool first) {
    final open = _open == a.id;
    final removable = s.canRemoveAccount(a.id);
    return Container(
      decoration: BoxDecoration(
        color: open ? pz.rowOpen : Colors.transparent,
        border: first ? null : Border(top: BorderSide(color: pz.line)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 60,
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _open = open ? null : a.id),
                    child: Padding(
                      padding: EdgeInsets.only(
                        left: 16,
                        right: removable ? 0 : 16,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  a.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: inter(
                                    15,
                                    w: FontWeight.w600,
                                    c: pz.text,
                                  ),
                                ),
                                if (a.type != null)
                                  Text(a.type!, style: inter(12, c: pz.muted)),
                              ],
                            ),
                          ),
                          Text(
                            inr(s.balanceOf(a.id)),
                            style: inter(15, w: FontWeight.w600, c: pz.text),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (removable)
                  IconButton(
                    tooltip: 'Remove',
                    onPressed: () => s.removeAccount(a),
                    icon: PzIcon(
                      PzIcons.close,
                      size: 16,
                      color: pz.muted,
                      stroke: 2,
                    ),
                  ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 500),
            curve: pzEase,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: AccountForm(
                      draft: AccountDraft.of(a, s.balanceOf(a.id)),
                      onChanged: (d) {
                        if (!d.valid) return;
                        s.updateAccount(
                          a,
                          name: d.name,
                          type: d.type,
                          balancePaise: d.balancePaise,
                        );
                      },
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _addCard(AppState s) {
    return PzCard(
      key: const ValueKey('account-add'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AccountForm(
            key: ValueKey('account-form-$_formKey'),
            draft: _new,
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          PzPrimaryButton(
            onPressed: _new.valid
                ? () async {
                    await _saveNew(s);
                    setState(() {
                      _edit = false;
                      _open = null;
                    });
                  }
                : null,
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}

/// Values for an account's inline form.
class AccountDraft {
  AccountDraft();
  AccountDraft.of(BankAccount a, int balance)
    : name = a.name,
      type = a.type ?? kAccountTypes.first,
      balancePaise = balance;

  String name = '';
  String type = kAccountTypes.first;
  int? balancePaise;

  bool get valid => name.trim().isNotEmpty && balancePaise != null;

  void clear() {
    name = '';
    type = kAccountTypes.first;
    balancePaise = null;
  }
}

/// Bank name, type (a row of choices) and balance.
class AccountForm extends StatefulWidget {
  const AccountForm({super.key, required this.draft, required this.onChanged});
  final AccountDraft draft;
  final ValueChanged<AccountDraft> onChanged;

  @override
  State<AccountForm> createState() => _AccountFormState();
}

class _AccountFormState extends State<AccountForm> {
  late final _name = TextEditingController(text: widget.draft.name);
  late final _balance = TextEditingController(
    text: widget.draft.balancePaise == null
        ? ''
        : fieldFromPaise(widget.draft.balancePaise!),
  );

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    final d = widget.draft;
    InputDecoration deco(String hint) => InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: inter(15, c: pz.muted),
      filled: true,
      fillColor: pz.chipGround,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
    return Column(
      children: [
        TextField(
          // keyboard must not learn payees, names or notes
          enableIMEPersonalizedLearning: false,
          enableSuggestions: false,
          autocorrect: false,
          controller: _name,
          textCapitalization: TextCapitalization.words,
          style: inter(15, c: pz.text),
          decoration: deco('Bank name'),
          onChanged: (v) {
            d.name = v;
            widget.onChanged(d);
          },
        ),
        const SizedBox(height: 8),
        SlideSegment(
          labels: kAccountTypes,
          index: kAccountTypes.indexOf(d.type).clamp(0, 4),
          height: 36,
          onChanged: (i) {
            setState(() => d.type = kAccountTypes[i]);
            widget.onChanged(d);
          },
        ),
        const SizedBox(height: 8),
        TextField(
          // keyboard must not learn payees, names or notes
          enableIMEPersonalizedLearning: false,
          enableSuggestions: false,
          autocorrect: false,
          controller: _balance,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [IndianAmountFormatter()],
          style: inter(15, c: pz.text),
          decoration: deco('Balance').copyWith(
            prefixText: '₹ ',
            prefixStyle: inter(15, c: pz.text),
          ),
          onChanged: (v) {
            d.balancePaise = paiseFromField(v);
            widget.onChanged(d);
          },
        ),
      ],
    );
  }
}
