import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../backup/backup.dart';
import '../../backup/backup_password.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../widgets/common.dart';

/// Backup (Afsal, Dec 4): the first time, set a password (8+ characters,
/// not a common one) and confirm it; Pause remembers it on this phone.
/// Then Android's "Save to" screen saves one locked file. True when saved.
Future<bool> runBackup(BuildContext context, AppState s) async {
  var pw = await BackupPassword.store.read();
  if (pw == null) {
    if (!context.mounted) return false;
    pw = await showPasswordSheet(context, confirm: true);
    if (pw == null) return false;
    await BackupPassword.store.write(pw);
  }
  final ok = await Backup.export(s.repo, pw, s.now);
  if (ok) await s.markBackedUp();
  return ok;
}

/// Restore: (after one confirm when there is data to replace) pick the
/// file, enter its password (wrong one shakes), then everything comes back.
/// True when restored.
Future<bool> runRestore(
  BuildContext context,
  AppState s, {
  bool confirm = true,
}) async {
  final pz = Pz.of(context);
  if (confirm) {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: pz.card,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        title: Text(
          'Replace everything on this phone?',
          style: inter(17, w: FontWeight.w600, c: pz.text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(
              'Cancel',
              style: inter(15, w: FontWeight.w600, c: pz.muted),
            ),
          ),
          TextButton(
            key: const ValueKey('restore-confirm'),
            onPressed: () => Navigator.pop(c, true),
            child: Text(
              'Restore',
              style: inter(15, w: FontWeight.w600, c: pz.accentInk),
            ),
          ),
        ],
      ),
    );
    if (yes != true) return false;
  }
  final bytes = await Backup.pick();
  if (bytes == null || !context.mounted) return false;
  if (!Backup.looksLikeBackup(bytes)) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(const SnackBar(content: Text('Not a Pause backup')));
    return false;
  }
  Map<String, List<Map<String, Object?>>>? data;
  final pw = await showPasswordSheet(
    context,
    confirm: false,
    check: (p) async {
      try {
        data = await Backup.open(bytes, p);
        return true;
      } on BackupError {
        return false;
      }
    },
  );
  if (pw == null || data == null) return false;
  await s.repo.restore(data!);
  await BackupPassword.store.write(pw);
  await s.load();
  return true;
}

/// Password sheet. [confirm]: set a new one (typed twice, must be strong).
/// Otherwise [check] decides; a refused password shakes the field.
Future<String?> showPasswordSheet(
  BuildContext context, {
  required bool confirm,
  Future<bool> Function(String)? check,
}) {
  final pz = Pz.of(context);
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: pz.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (c) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
      child: _PasswordSheet(confirm: confirm, check: check),
    ),
  );
}

class _PasswordSheet extends StatefulWidget {
  const _PasswordSheet({required this.confirm, this.check});
  final bool confirm;
  final Future<bool> Function(String)? check;

  @override
  State<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<_PasswordSheet>
    with SingleTickerProviderStateMixin {
  final _pw = TextEditingController();
  final _again = TextEditingController();
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  bool _busy = false;

  @override
  void dispose() {
    _pw.dispose();
    _again.dispose();
    _shake.dispose();
    super.dispose();
  }

  bool get _ready => widget.confirm
      ? _pw.text.length >= BackupPassword.minLength &&
            _again.text.length >= BackupPassword.minLength
      : _pw.text.isNotEmpty;

  Future<void> _submit() async {
    if (!_ready || _busy) return;
    final p = _pw.text;
    if (widget.confirm) {
      if (p != _again.text || !BackupPassword.strong(p)) {
        _shake.forward(from: 0);
        return;
      }
      Navigator.pop(context, p);
      return;
    }
    setState(() => _busy = true);
    final ok = await widget.check!(p);
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      Navigator.pop(context, p);
    } else {
      _pw.clear();
      _shake.forward(from: 0);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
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
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
    );
    Widget field(TextEditingController c, String hint, Key key, bool focus) =>
        TextField(
          key: key,
          controller: c,
          autofocus: focus,
          obscureText: true,
          enableSuggestions: false,
          autocorrect: false,
          enableIMEPersonalizedLearning: false,
          style: inter(16, c: pz.text),
          decoration: deco(hint),
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => _submit(),
        );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AnimatedBuilder(
              animation: _shake,
              builder: (_, child) => Transform.translate(
                offset: Offset(
                  10 *
                      math.sin(_shake.value * math.pi * 6) *
                      (1 - _shake.value),
                  0,
                ),
                child: child,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  field(
                    _pw,
                    'Backup password',
                    const ValueKey('backup-pw'),
                    true,
                  ),
                  if (widget.confirm) ...[
                    const SizedBox(height: 8),
                    field(
                      _again,
                      'Confirm password',
                      const ValueKey('backup-pw-again'),
                      false,
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            PzPrimaryButton(
              onPressed: _ready && !_busy ? _submit : null,
              child: Text(widget.confirm ? 'Save backup' : 'Restore'),
            ),
          ],
        ),
      ),
    );
  }
}
