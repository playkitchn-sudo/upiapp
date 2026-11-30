import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/db.dart';
import 'sms/sms_channel.dart';
import 'state/app_state.dart';
import 'theme/tokens.dart';
import 'ui/money/correct_screen.dart';
import 'ui/pay/pay_screen.dart';
import 'ui/widgets/common.dart';
import 'ui/setup/setup_screen.dart';
import 'ui/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  final db = await openEncryptedDb();
  final state = AppState(Repo(db));
  await state.load();
  runApp(PauseApp(state: state));
}

class PauseApp extends StatefulWidget {
  const PauseApp({super.key, required this.state});

  final AppState state;

  @override
  State<PauseApp> createState() => _PauseAppState();
}

class _PauseAppState extends State<PauseApp> with WidgetsBindingObserver {
  final _nav = GlobalKey<NavigatorState>();
  bool _syncing = false;

  AppState get s => widget.state;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await _resolvePending();
      await _syncSms();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _syncSms();
  }

  /// A payment handed to the UPI app when Pause was closed before the result
  /// came back. Only checked at cold start: while Pause is alive, the Pay
  /// screen is still waiting for that result itself.
  Future<void> _resolvePending() async {
    final d = s.pending;
    final ctx = _nav.currentContext;
    if (d == null || ctx == null || !s.setupDone) return;
    final yes = await askDidItGoThrough(ctx, d.amountPaise, d.name);
    if (yes) {
      await s.recordPayment(d, success: true);
    } else {
      await s.setPending(null);
    }
  }

  Future<void> _syncSms() async {
    // While a handoff is open the Pay screen records it first; its bank SMS
    // is matched on the next sync instead of being counted twice.
    if (_syncing || !s.setupDone || !s.smsEnabled || s.pending != null) return;
    _syncing = true;
    try {
      if (!await SmsChannel.hasPermission()) return;
      final since = s.smsSyncedTo ?? s.now.subtract(const Duration(days: 1));
      await s.applySms(await SmsChannel.readSince(since));
    } finally {
      _syncing = false;
    }
    _offerSmsCheck();
  }

  /// A bank SMS showed more money than Pause has. SMS can be wrong, so the
  /// balance isn't raised; a short note offers Correct with that figure.
  void _offerSmsCheck() {
    final v = s.smsCheck;
    final ctx = _nav.currentContext;
    if (v == null || ctx == null) return;
    s.clearSmsCheck();
    ScaffoldMessenger.of(ctx).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 8),
        content: Text('Bank SMS: ${inr(v)}'),
        action: SnackBarAction(
          label: 'Check',
          onPressed: () =>
              _nav.currentState?.push(pzRoute(CorrectScreen(initialPaise: v))),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: s,
      child: ListenableBuilder(
        listenable: s,
        builder: (context, _) => MaterialApp(
          navigatorKey: _nav,
          title: 'Pause',
          debugShowCheckedModeBanner: false,
          theme: pzTheme(Brightness.light),
          darkTheme: pzTheme(Brightness.dark),
          home: s.setupDone
              ? const Shell(key: ValueKey('shell'))
              : const SetupScreen(key: ValueKey('setup')),
        ),
      ),
    );
  }
}
