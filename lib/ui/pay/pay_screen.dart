import 'dart:async';

import 'package:flutter/services.dart';

import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../../upi/upi_channel.dart';
import '../../upi/upi_response.dart';
import '../../upi/upi_uri.dart';
import '../widgets/common.dart';
import 'categorize.dart';
import 'pay_log_screen.dart';

enum PaySource { scan, upiId, payAgain, fixed }

class PayArgs {
  const PayArgs({
    required this.source,
    this.request,
    this.vpa,
    this.name,
    this.amountPaise,
    this.fixedId,
  });

  factory PayArgs.fromQr(UpiPayRequest r) =>
      PayArgs(source: PaySource.scan, request: r);

  final PaySource source;

  /// The scanned code, kept whole so merchant fields (mc, tr, sign) go on.
  final UpiPayRequest? request;
  final String? vpa;
  final String? name;

  /// Pre-filled amount (fixed cost). Only a QR amount is locked.
  final int? amountPaise;
  final String? fixedId;
}

/// Pay: payee and amount, what it is for, then hand-off to the UPI app.
/// The balance rolls down when Pay is tapped and back up if it doesn't go
/// through.
class PayScreen extends StatefulWidget {
  const PayScreen({super.key, required this.args});
  final PayArgs args;

  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> with WidgetsBindingObserver {
  late final TextEditingController _vpa = TextEditingController(
    text: widget.args.request?.payeeVpa ?? widget.args.vpa ?? '',
  );
  late final TextEditingController _amount = TextEditingController(
    text: _initialAmount == null ? '' : fieldFromPaise(_initialAmount!),
  );
  final _note = TextEditingController();
  final _amountFocus = FocusNode();
  final _vpaFocus = FocusNode();
  late Choice _choice;
  int? _preview; // balance shown while paying
  bool _busy = false;
  Timer? _launch;

  int? get _initialAmount =>
      widget.args.request?.amountPaise ?? widget.args.amountPaise;
  bool get _locked => widget.args.request?.amountLocked ?? false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _choice = const Choice(categoryId: 'food');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _applyMemory(_vpa.text);
      if (_initialAmount == null && _vpa.text.isNotEmpty)
        _amountFocus.requestFocus();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _launch?.cancel();
    _vpa.dispose();
    _amount.dispose();
    _note.dispose();
    _amountFocus.dispose();
    _vpaFocus.dispose();
    super.dispose();
  }

  /// Pre-select the type and category used last time for this payee.
  void _applyMemory(String vpa) {
    final s = AppScope.read(context);
    final p = s.payees[vpa.trim()];
    final known = s.personByVpa(vpa);
    // Typing a new UPI ID while a person is chosen: it's theirs, saved now.
    if (known == null &&
        _choice.kind.withPerson &&
        _choice.personId != null &&
        _canEditVpa) {
      s.linkVpa(_choice.personId, vpa.trim());
      return;
    }
    if (known != null) {
      // A UPI ID already saved for someone picks that person.
      final kind = _choice.kind.withPerson
          ? _choice.kind
          : (p != null && p.kind.withPerson ? p.kind : TxKind.lent);
      setState(
        () => _choice = Choice(
          kind: kind,
          categoryId: _choice.categoryId,
          personId: known.id,
        ),
      );
    } else if (p != null) {
      setState(
        () => _choice = Choice(
          kind: p.kind,
          categoryId: p.categoryId ?? 'food',
          sub: p.sub,
          personId: p.personId,
        ),
      );
    } else {
      final first = s.tiles(CatGroup.expense).firstOrNull;
      setState(() => _choice = Choice(categoryId: first?.id ?? 'misc'));
    }
  }

  bool get _canEditVpa =>
      widget.args.request == null && widget.args.source == PaySource.upiId;

  /// Choosing a person shows their UPI ID and moves to the amount; with no
  /// UPI ID saved the field is cleared and the caret waits there.
  void _onChoice(AppState s, Choice c, bool canEditVpa) {
    final picked =
        canEditVpa &&
        c.kind.withPerson &&
        c.personId != null &&
        c.personId != _choice.personId;
    setState(() => _choice = c);
    if (!picked) return;
    final v = s.person(c.personId)?.vpa;
    final typed = _vpa.text.trim();
    if (v == null && isValidVpa(typed) && s.personByVpa(typed) == null) {
      // A UPI ID typed for someone new: it becomes theirs.
      s.linkVpa(c.personId, typed);
      _amountFocus.requestFocus();
      return;
    }
    _vpa.text = v ?? '';
    if (v == null) {
      _vpaFocus.requestFocus();
    } else {
      _amountFocus.requestFocus();
    }
  }

  String get _name {
    final s = AppScope.read(context);
    final v = _vpa.text.trim();
    return widget.args.request?.payeeName ??
        widget.args.name ??
        s.personByVpa(v)?.name ??
        s.payees[v]?.name ??
        v.split('@').first;
  }

  int? get _paise =>
      _locked ? widget.args.request!.amountPaise : paiseFromField(_amount.text);

  bool get _ready =>
      !_busy && isValidVpa(_vpa.text) && (_paise ?? 0) > 0 && _choice.complete;

  TxSource get _txSource => switch (widget.args.source) {
    PaySource.scan => TxSource.scan,
    PaySource.upiId => TxSource.upiId,
    PaySource.payAgain => TxSource.payAgain,
    PaySource.fixed => TxSource.fixed,
  };

  Future<void> _pay([PayMode mode = PayMode.auto]) async {
    if (!_ready) return;
    final s = AppScope.read(context);
    FocusScope.of(context).unfocus();
    final amount = _paise!;
    setState(() {
      _busy = true;
      _preview = s.balance - amount;
    });
    // Let the balance finish rolling, then open the UPI app.
    _launch = Timer(
      const Duration(milliseconds: 950),
      () => _handOff(amount, mode),
    );
  }

  /// Long-press on Pay: try one handoff mode for this payment only.
  Future<void> _pickMode() async {
    if (!_ready) return;
    final pz = Pz.of(context);
    Widget row(BuildContext c, PayMode? m, String label) => ListTile(
      dense: true,
      title: Text(label, style: inter(16, c: pz.text)),
      onTap: () => Navigator.pop(c, m ?? PayMode.auto),
    );
    final mode = await showModalBottomSheet<PayMode>(
      context: context,
      backgroundColor: pz.card,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final m in PayMode.values.skip(1)) row(c, m, m.label),
              Divider(color: pz.line, height: 1),
              ListTile(
                dense: true,
                title: Text('Payment log', style: inter(16, c: pz.muted)),
                onTap: () {
                  Navigator.pop(c);
                  Navigator.push(context, pzRoute(const PayLogScreen()));
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (mode != null && mode != PayMode.auto && mounted) _pay(mode);
  }

  Future<void> _handOff(int amount, PayMode mode) async {
    final s = AppScope.read(context);
    final req =
        widget.args.request ?? UpiPayRequest.manual(_vpa.text, name: _name);
    final note = _note.text;
    final uri = switch (mode) {
      PayMode.auto => req.buildUri(
        amountPaise: amount,
        note: note,
        withAmount: false,
      ),
      PayMode.asScanned =>
        req.scanned ??
            req.buildUri(amountPaise: amount, note: note, withAmount: false),
      PayMode.withPrice => req.testUri(amount, withPrice: true),
      PayMode.withoutPrice => req.testUri(amount, withPrice: false),
      PayMode.rebuiltWithPrice => req.buildUri(
        amountPaise: amount,
        note: note,
        rebuild: true,
      ),
      PayMode.rebuiltWithoutPrice => req.buildUri(
        note: note,
        withAmount: false,
        rebuild: true,
        keepFixed: false,
      ),
      PayMode.openApp => null,
    };
    final draft = PayDraft(
      id: newId(),
      vpa: req.payeeVpa,
      name: _name,
      amountPaise: amount,
      kind: _choice.kind,
      source: _txSource,
      startedAt: s.now,
      categoryId: _choice.categoryId,
      sub: _choice.sub,
      personId: _choice.personId,
      note: _note.text.trim().isEmpty ? null : _note.text.trim(),
      fixedId: widget.args.fixedId,
    );
    await s.setPending(draft);
    // The UPI ID belongs to this person from the first try, whatever the
    // UPI app does with the payment.
    if (draft.kind.withPerson) await s.linkVpa(draft.personId, draft.vpa);
    // UPI apps refuse person-to-person payments that another app starts.
    // For a person, Pause copies the UPI ID and opens the UPI app; the user
    // pays there, and Pause asks if it went through when they come back
    // (the bank SMS then confirms it).
    // A dynamic QR (amount fixed by the shop's machine, like a Bharat QR on
    // a POS) always fails when passed on, so it is paid by hand too: Pause
    // has the amount, and he scans the machine again in the UPI app.
    final byHand =
        mode == PayMode.openApp || (mode == PayMode.auto && req.goesByHand);
    final app = await preferredUpiApp(s);
    await s.logPayment(
      PayLogEntry(
        at: DateTime.now(),
        mode: mode == PayMode.auto
            ? (byHand ? 'Normal: open UPI app' : 'Normal: link')
            : mode.label,
        app: app,
        payee: req.payeeVpa,
        kind: _kindOf(req),
        amountPaise: amount,
        link: byHand ? null : uri,
      ),
    );
    if (byHand) return _payInUpiApp(s, req, draft, amount);
    final opened = DateTime.now();
    UpiResponse res;
    try {
      res = await UpiChannel.pay(uri!, package: app);
    } on UpiLaunchException catch (e) {
      await s.updateLastLog(outcome: 'could not open: ${e.message}');
      await s.setPending(null);
      _rollBack();
      return;
    }
    await s.logResult(res);
    if (!mounted) return;
    var outcome = res.outcome;
    // Some UPI apps return "cancelled" with no data even after a payment.
    // A quick back press is a real cancel; a longer visit might have paid.
    final longVisit =
        DateTime.now().difference(opened) > const Duration(seconds: 8);
    if (outcome == UpiOutcome.unclear ||
        outcome == UpiOutcome.pending ||
        (outcome == UpiOutcome.cancelled && longVisit)) {
      final yes = await askDidItGoThrough(context, amount, _name);
      await s.updateLastLog(answer: yes ? 'Yes' : 'No');
      outcome = yes ? UpiOutcome.success : UpiOutcome.cancelled;
    }
    switch (outcome) {
      case UpiOutcome.success:
        await s.recordPayment(
          draft,
          success: true,
          upiRef: res.approvalRef ?? res.txnRef,
          upiTxnId: res.txnId,
          raw: res.raw,
        );
        if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
      case UpiOutcome.failure:
        await s.recordPayment(
          draft,
          success: false,
          upiTxnId: res.txnId,
          raw: res.raw,
        );
        _rollBack();
      default:
        await s.setPending(null);
        _rollBack();
    }
  }

  /// What Pause saw in the code, for the payment log.
  String _kindOf(UpiPayRequest req) {
    final scan = widget.args.source == PaySource.scan;
    final parts = <String>[
      if (!scan)
        widget.args.source.name
      else if (req.scanned == null)
        'Bharat QR'
      else if (req.isMerchant)
        'shop QR'
      else
        'person QR',
      if (req.isSigned) 'signed',
      if (req.amountLocked) 'fixed amount',
      if (req.extra['mc'] != null) 'mc=${req.extra['mc']}',
    ];
    return parts.join(' · ');
  }

  Completer<void>? _back;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _back?.complete();
    _back = state == AppLifecycleState.resumed ? null : _back;
  }

  Future<void> _payInUpiApp(
    AppState s,
    UpiPayRequest req,
    PayDraft draft,
    int amount,
  ) async {
    await Clipboard.setData(ClipboardData(text: req.payeeVpa));
    final back = _back = Completer<void>();
    try {
      await UpiChannel.open(await preferredUpiApp(s));
    } on UpiLaunchException catch (e) {
      await s.updateLastLog(outcome: 'could not open: ${e.message}');
      _back = null;
      await s.setPending(null);
      _rollBack();
      return;
    }
    await back.future;
    if (!mounted) return;
    final yes = await askDidItGoThrough(context, amount, _name);
    await s.updateLastLog(outcome: 'opened only', answer: yes ? 'Yes' : 'No');
    if (yes) {
      await s.recordPayment(draft, success: true);
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } else {
      await s.setPending(null);
      _rollBack();
    }
  }

  void _rollBack() {
    if (!mounted) return;
    setState(() {
      _preview = null;
      _busy = false;
    });
  }

  void _cancel() {
    if (_busy && _launch?.isActive == true) {
      _launch!.cancel();
      _rollBack();
      return;
    }
    Navigator.maybePop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final paise = _paise;
    final canEditVpa =
        widget.args.request == null && widget.args.source == PaySource.upiId;

    return PopScope(
      canPop: !_busy,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _cancel();
      },
      child: Scaffold(
        backgroundColor: pz.ground,
        body: Column(
          children: [
            PzHeader(
              balance: _preview ?? s.balance,
              leading: PzBackRow(onBack: _cancel, onCancel: _cancel),
            ),
            Expanded(
              child: PzRise(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  children: [
                    _payeeCard(pz, canEditVpa),
                    const SizedBox(height: 12),
                    CategorizeSection(
                      value: _choice,
                      onChanged: (c) => _onChoice(s, c, canEditVpa),
                    ),
                    const SizedBox(height: 12),
                    NoteField(controller: _note),
                    const SizedBox(height: 20),
                    PzPrimaryButton(
                      onPressed: _ready ? _pay : null,
                      onLongPress: _pickMode,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          const Text('Pay '),
                          if (paise != null && paise > 0)
                            Text(
                              inr(paise),
                              style: inter(
                                24,
                                w: FontWeight.w600,
                                c: Colors.white,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        'Opens UPI app',
                        style: inter(12, c: pz.muted),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _payeeCard(Pz pz, bool canEditVpa) {
    final amountStyle = inter(30, w: FontWeight.w600, c: pz.text, ls: -0.5);
    final name = _vpa.text.isEmpty ? '' : _name;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 430),
      curve: Interval(0.18, 1, curve: pzOut),
      builder: (_, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, -10 * (1 - t)), child: c),
      ),
      child: PzCard(
        padding: const EdgeInsets.fromLTRB(14, 14, 16, 14),
        child: Row(
          children: [
            PzAvatar(name.isEmpty ? '@' : name, size: 44, ring: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (name.isNotEmpty)
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: inter(16, w: FontWeight.w600, c: pz.text),
                    ),
                  canEditVpa
                      ? TextField(
                          // keyboard must not learn payees, names or notes
                          enableIMEPersonalizedLearning: false,
                          enableSuggestions: false,
                          autocorrect: false,
                          controller: _vpa,
                          focusNode: _vpaFocus,
                          autofocus: _vpa.text.isEmpty,
                          keyboardType: TextInputType.emailAddress,
                          style: inter(13, c: pz.muted),
                          onChanged: (v) {
                            if (isValidVpa(v)) _applyMemory(v);
                            setState(() {});
                          },
                          decoration: InputDecoration(
                            isCollapsed: true,
                            border: InputBorder.none,
                            hintText: 'UPI ID',
                            hintStyle: inter(15, c: pz.muted),
                          ),
                        )
                      : Text(
                          _vpa.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: inter(13, c: pz.muted),
                        ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            if (_locked)
              Text(inr(widget.args.request!.amountPaise!), style: amountStyle)
            else ...[
              Text('₹', style: amountStyle),
              IntrinsicWidth(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 60),
                  child: TextField(
                    // keyboard must not learn payees, names or notes
                    enableIMEPersonalizedLearning: false,
                    enableSuggestions: false,
                    autocorrect: false,
                    controller: _amount,
                    focusNode: _amountFocus,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textAlign: TextAlign.right,
                    inputFormatters: [IndianAmountFormatter()],
                    style: amountStyle,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      border: InputBorder.none,
                      hintText: '0',
                      hintStyle: amountStyle.copyWith(
                        color: pz.text.withValues(alpha: 0.3),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The UPI app chosen in Profile if it is still installed, else BHIM, else
/// PhonePe, else any installed UPI app. Never Android's chooser: an unknown
/// app could take the payment and report a fake success.
Future<String> preferredUpiApp(AppState s) async {
  try {
    final apps = (await UpiChannel.installedApps())
        .map((a) => a.package)
        .toList();
    final chosen = s.upiApp;
    if (chosen != null && apps.contains(chosen)) return chosen;
    if (apps.contains(UpiApp.bhim.package)) return UpiApp.bhim.package;
    if (apps.contains(UpiApp.phonePe.package)) return UpiApp.phonePe.package;
    if (apps.isNotEmpty) return apps.first;
  } catch (_) {}
  return UpiApp.bhim.package;
}

/// "Did the payment go through?" when the UPI app gives no clear answer, or
/// the app was closed during the handoff.
/// How Pay hands the payment over. [auto] is the normal rule; the others
/// are every way tried so far, picked by long-pressing Pay to test QRs in
/// the field (Afsal, Dec 2).
enum PayMode {
  auto('Normal'),
  asScanned('Link as scanned'),
  withPrice('Link with price'),
  withoutPrice('Link without price'),
  rebuiltWithPrice('Pause link with price'),
  rebuiltWithoutPrice('Pause link without price'),
  openApp('Open UPI app');

  const PayMode(this.label);
  final String label;
}

Future<bool> askDidItGoThrough(
  BuildContext context,
  int paise,
  String name,
) async {
  final pz = Pz.of(context);
  final yes = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (c) => AlertDialog(
      backgroundColor: pz.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      title: Text(
        'Did the payment go through?',
        style: inter(17, w: FontWeight.w600, c: pz.text),
      ),
      content: Text('${inr(paise)} · $name', style: inter(15, c: pz.muted)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: Text(
            'No',
            style: inter(15, w: FontWeight.w600, c: pz.muted),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          child: Text(
            'Yes',
            style: inter(15, w: FontWeight.w600, c: pz.accentInk),
          ),
        ),
      ],
    ),
  );
  return yes ?? false;
}
