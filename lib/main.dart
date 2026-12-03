import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/db.dart';
import 'sms/sms_channel.dart';
import 'state/app_state.dart';
import 'theme/tokens.dart';
import 'ui/lock_screen.dart';
import 'ui/pay/pay_screen.dart';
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

  /// App lock: asked on a fresh start, and again after 5 minutes away
  /// (never while a payment is out in the UPI app).
  late bool _locked = s.setupDone && s.appLock;
  late final bool _lockedAtStart = _locked;
  late bool _startUnlocked = !_lockedAtStart;
  DateTime? _awaySince;

  AppState get s => widget.state;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!_locked) await _resolvePending();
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
    if (state == AppLifecycleState.paused) _awaySince ??= DateTime.now();
    if (state == AppLifecycleState.resumed) {
      final away = _awaySince;
      _awaySince = null;
      if (s.appLock &&
          s.pending == null &&
          away != null &&
          DateTime.now().difference(away) > const Duration(minutes: 5)) {
        setState(() => _locked = true);
      }
      _syncSms();
    }
  }

  void _unlocked() {
    setState(() => _locked = false);
    if (_lockedAtStart) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _resolvePending());
    }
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
          // Locked at start: the Shell (and its coin opening) waits for
          // the unlock. Locked later: the lock covers whatever is open.
          home: !s.setupDone
              ? const SetupScreen(key: ValueKey('setup'))
              : (_locked && _lockedAtStart && !_startUnlocked)
              ? LockScreen(
                  key: const ValueKey('lock'),
                  onUnlocked: () {
                    _startUnlocked = true;
                    _unlocked();
                  },
                )
              : const Shell(key: ValueKey('shell')),
          builder: (context, child) => Stack(
            children: [
              ?child,
              if (_locked && _startUnlocked)
                Positioned.fill(child: LockScreen(onUnlocked: _unlocked)),
            ],
          ),
        ),
      ),
    );
  }
}
