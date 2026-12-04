import 'package:material_ui/material_ui.dart';

import '../security/app_lock.dart';
import '../theme/tokens.dart';

/// Shown while Pause is locked: the maroon splash with the ₹ coin. The
/// phone's unlock prompt opens by itself; tapping the coin asks again.
class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onUnlocked});
  final VoidCallback onUnlocked;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _ask());
  }

  Future<void> _ask() async {
    if (_asking) return;
    _asking = true;
    // Screen lock removed from the phone since: nothing to ask, let him in.
    final ok = !await AppLock.available() || await AppLock.unlock();
    _asking = false;
    if (ok && mounted) widget.onUnlocked();
  }

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return Material(
      color: pz.header,
      child: Center(
        child: Semantics(
          button: true,
          label: 'Unlock',
          child: GestureDetector(
            key: const ValueKey('lock-coin'),
            onTap: _ask,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: pz.accent,
                border: Border.all(color: pz.gold, width: 10),
              ),
              alignment: Alignment.center,
              child: Text(
                '₹',
                style: fraunces(73, w: FontWeight.w600, c: Colors.white),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
