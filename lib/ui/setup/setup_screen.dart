import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../sms/sms_channel.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../money/fixed_screen.dart';
import '../../upi/upi_channel.dart';
import '../profile/backup_flow.dart';
import '../profile/profile_screen.dart';
import '../widgets/common.dart';
import '../widgets/icons.dart';

/// First-time setup, one screen in four steps: name, bank balance (with the
/// optional "Read bank SMS" switch), monthly budget, fixed costs.
class SetupScreen extends StatefulWidget {
  const SetupScreen({super.key});

  @override
  State<SetupScreen> createState() => _SetupScreenState();
}

class _SetupScreenState extends State<SetupScreen> {
  int _step = 0;

  /// First open: Start fresh or Restore backup (Afsal, Dec 4).
  bool _fresh = false;
  final _name = TextEditingController();
  final _balance = TextEditingController();
  final _budget = TextEditingController();
  bool _sms = false;
  bool _smsAvailable = false;
  String? _tail; // account named by the bank SMS the balance came from
  final List<FixedItem> _fixed = [];
  final _draft = FixedDraft();
  bool _adding = false;
  List<UpiApp>? _apps;
  String? _upiApp;

  @override
  void initState() {
    super.initState();
    SmsChannel.available().then((v) {
      if (mounted) setState(() => _smsAvailable = v);
    });
    UpiChannel.installedApps().catchError((Object _) => const <UpiApp>[]).then((
      v,
    ) {
      if (mounted) setState(() => _apps = v);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    _budget.dispose();
    super.dispose();
  }

  Future<void> _toggleSms(bool on) async {
    if (!on) {
      setState(() => _sms = false);
      return;
    }
    final ok = await SmsChannel.requestPermission();
    if (!mounted) return;
    setState(() => _sms = ok);
    if (ok && _balance.text.isEmpty) {
      final b = await SmsChannel.latestBalance();
      if (b != null && mounted) {
        setState(() {
          _tail = b.accountTail;
          _balance.text = fieldFromPaise(b.balancePaise!);
        });
      }
    }
  }

  Future<void> _start() async {
    final s = AppScope.read(context);
    if (_upiApp != null) await s.setUpiApp(_upiApp);
    await s.completeSetup(
      name: _name.text,
      balancePaise: paiseFromField(_balance.text) ?? 0,
      budgetPaise: paiseFromField(_budget.text),
      sms: _sms,
      accountTail: _sms ? _tail : null,
      fixedItems: _fixed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    final name = _name.text.trim();
    final bal = paiseFromField(_balance.text);

    final dots = Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < 5; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              width: i == _step ? 18 : 6,
              height: 6,
              margin: const EdgeInsets.symmetric(horizontal: 3),
              decoration: BoxDecoration(
                color: i <= _step
                    ? pz.goldText
                    : Colors.white.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
        ],
      ),
    );

    final Widget body = switch (_step) {
      0 => _card(pz, [
        const PzLabel('Your name'),
        TextField(
          // keyboard must not learn payees, names or notes
          enableIMEPersonalizedLearning: false,
          enableSuggestions: false,
          autocorrect: false,
          controller: _name,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          onChanged: (_) => setState(() {}),
          style: inter(24, w: FontWeight.w600, c: pz.text),
          decoration: const InputDecoration(
            isCollapsed: true,
            border: InputBorder.none,
            contentPadding: EdgeInsets.only(top: 6),
          ),
        ),
      ]),
      1 => Column(
        children: [
          AmountCard(
            label: 'Bank balance',
            controller: _balance,
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
          if (_smsAvailable) ...[
            const SizedBox(height: 12),
            PzCard(
              padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text('Read bank SMS', style: inter(15, c: pz.text)),
                  ),
                  Switch(
                    value: _sms,
                    activeThumbColor: Colors.white,
                    activeTrackColor: pz.accent,
                    onChanged: _toggleSms,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
      2 => AmountCard(
        label: 'Monthly budget',
        controller: _budget,
        autofocus: true,
        onChanged: (_) => setState(() {}),
      ),
      3 => PzCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PzLabel(
              'Pay with',
              padding: EdgeInsets.fromLTRB(16, 14, 16, 4),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Text(
                'You pay securely in your own UPI app. Pause never sees '
                'your PIN, it only keeps your spending up to date. '
                'Choose the UPI app you use every day.',
                style: inter(13, c: pz.muted, h: 18),
              ),
            ),
            UpiAppList(
              apps: _apps,
              selected: _upiApp,
              onPick: (p) => setState(() => _upiApp = p),
            ),
          ],
        ),
      ),
      _ => PzCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const PzLabel(
              'Fixed monthly expenses',
              padding: EdgeInsets.fromLTRB(16, 14, 16, 6),
            ),
            for (var i = 0; i < _fixed.length; i++)
              Container(
                height: 56,
                padding: const EdgeInsets.only(left: 16),
                decoration: BoxDecoration(
                  border: i == 0
                      ? null
                      : Border(top: BorderSide(color: pz.line)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _fixed[i].name,
                            style: inter(15, w: FontWeight.w600, c: pz.text),
                          ),
                          Text(
                            '${ordinal(_fixed[i].day)} · ${monthsLabel(_fixed[i].months)}',
                            style: inter(12, c: pz.muted),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      inr(_fixed[i].amountPaise),
                      style: inter(15, w: FontWeight.w600, c: pz.text),
                    ),
                    IconButton(
                      tooltip: 'Remove',
                      onPressed: () => setState(() => _fixed.removeAt(i)),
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
              child: _adding
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      child: FixedForm(
                        draft: _draft,
                        onChanged: (_) => setState(() {}),
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
            TextButton.icon(
              onPressed: !_adding
                  ? () => setState(() => _adding = true)
                  : _draft.valid
                  ? () => setState(() {
                      _fixed.add(
                        _draft.build(AppScope.read(context).monthIndex),
                      );
                      _draft.clear();
                      _adding = false;
                    })
                  : null,
              icon: PzIcon(
                PzIcons.add,
                size: 18,
                color: _adding && !_draft.valid ? pz.line : pz.accentInk,
              ),
              label: Text(
                'Add',
                style: inter(
                  15,
                  w: FontWeight.w600,
                  c: _adding && !_draft.valid ? pz.muted : pz.accentInk,
                ),
              ),
            ),
          ],
        ),
      ),
    };

    final (String label, VoidCallback? action) = switch (_step) {
      0 => ('Continue', name.isEmpty ? null : () => setState(() => _step = 1)),
      1 => ('Next', bal == null ? null : () => setState(() => _step = 2)),
      2 => ('Next', () => setState(() => _step = 3)),
      3 => (
        'Next',
        _upiApp == null && (_apps?.isNotEmpty ?? true)
            ? null
            : () => setState(() => _step = 4),
      ),
      _ => ('Start', _start),
    };

    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step--);
      },
      child: Scaffold(
        backgroundColor: pz.ground,
        body: Column(
          children: [
            PzHeader(
              balance: bal ?? 0,
              leading: _step == 0
                  ? const PzLogoRow()
                  : PzBackRow(onBack: () => setState(() => _step--)),
              hero: _step == 0
                  ? Text(
                      name.isEmpty ? 'Hi' : 'Hi, $name',
                      style: fraunces(30, w: FontWeight.w500, c: pz.goldText),
                    )
                  : null,
              below: _fresh ? dots : null,
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: !_fresh
                    ? [
                        const SizedBox(height: 8),
                        PzPrimaryButton(
                          key: const ValueKey('start-fresh'),
                          onPressed: () => setState(() => _fresh = true),
                          child: const Text('Start fresh'),
                        ),
                        const SizedBox(height: 8),
                        Center(
                          child: TextButton(
                            key: const ValueKey('start-restore'),
                            onPressed: () => runRestore(
                              context,
                              AppScope.read(context),
                              confirm: false,
                            ),
                            child: Text(
                              'Restore backup',
                              style: inter(
                                15,
                                w: FontWeight.w600,
                                c: pz.accentInk,
                              ),
                            ),
                          ),
                        ),
                      ]
                    : [
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 300),
                          child: KeyedSubtree(
                            key: ValueKey(_step),
                            child: body,
                          ),
                        ),
                        const SizedBox(height: 20),
                        PzPrimaryButton(onPressed: action, child: Text(label)),
                      ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(Pz pz, List<Widget> children) => PzCard(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    ),
  );
}
