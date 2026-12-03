import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'history/history_screen.dart';
import 'home/home_screen.dart';
import 'insights/insights_screen.dart';
import 'widgets/icons.dart';
import 'widgets/intro_coin.dart';

enum PzTab { home, history, insights }

/// Tabs with the three-item bar: History | centre button | Insights.
/// The centre button scans on Home and goes Home from the other tabs.
class Shell extends StatefulWidget {
  const Shell({super.key});

  static ShellState of(BuildContext context) =>
      context.findAncestorStateOfType<ShellState>()!;

  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> {
  PzTab tab = PzTab.home;
  bool scanning = false;

  /// The coin opening plays once per fresh start of the app.
  static bool _introPlayed = false;
  bool _intro = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_introPlayed) {
      _introPlayed = true;
      _intro = !MediaQuery.disableAnimationsOf(context);
    }
  }

  void go(PzTab t) => setState(() {
    tab = t;
    scanning = false;
  });

  void setScanning(bool on) => setState(() => scanning = on);

  void _centre() {
    if (tab == PzTab.home) {
      setScanning(!scanning);
    } else {
      go(PzTab.home);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return PopScope(
      canPop: tab == PzTab.home && !scanning,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (scanning) {
          setScanning(false);
        } else {
          go(PzTab.home);
        }
      },
      child: Stack(
        children: [
          _scaffold(pz),
          if (_intro)
            Positioned.fill(
              child: IntroCoin(
                navHeight: 80 + MediaQuery.paddingOf(context).bottom,
                onDone: () => setState(() => _intro = false),
              ),
            ),
        ],
      ),
    );
  }

  Widget _scaffold(Pz pz) {
    return Scaffold(
      backgroundColor: pz.ground,
      resizeToAvoidBottomInset: false,
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: switch (tab) {
          PzTab.home => HomeScreen(
            key: const ValueKey('home'),
            scanning: scanning,
          ),
          PzTab.history => const HistoryScreen(key: ValueKey('history')),
          PzTab.insights => const InsightsScreen(key: ValueKey('insights')),
        },
      ),
      bottomNavigationBar: _NavBar(
        tab: tab,
        scanning: scanning,
        hideCentre: _intro,
        onTab: go,
        onCentre: _centre,
      ),
    );
  }
}

class _NavBar extends StatelessWidget {
  const _NavBar({
    required this.tab,
    required this.scanning,
    this.hideCentre = false,
    required this.onTab,
    required this.onCentre,
  });
  final PzTab tab;
  final bool scanning;
  final bool hideCentre;
  final ValueChanged<PzTab> onTab;
  final VoidCallback onCentre;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    Widget side(PzTab t, String icon, String label) {
      final on = tab == t;
      final c = on ? pz.accentInk : pz.muted;
      return Expanded(
        child: Semantics(
          selected: on,
          button: true,
          label: label,
          child: GestureDetector(
            key: ValueKey('tab-${t.name}'),
            behavior: HitTestBehavior.opaque,
            onTap: () => onTab(t),
            child: SizedBox(
              height: 56,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  PzIcon(icon, size: 22, color: c, stroke: on ? 1.8 : 1.6),
                  const SizedBox(height: 4),
                  Text(
                    label,
                    style: inter(
                      11,
                      w: on ? FontWeight.w600 : FontWeight.w500,
                      c: c,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final centreIcon = tab != PzTab.home
        ? PzIcons.home
        : (scanning ? PzIcons.close : PzIcons.scan);
    return SizedBox(
      height: 80 + bottom,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: pz.navBg,
                border: Border(top: BorderSide(color: pz.navLine)),
              ),
              padding: EdgeInsets.only(bottom: 12 + bottom),
              child: Row(
                children: [
                  side(PzTab.history, PzIcons.history, 'History'),
                  const Expanded(child: SizedBox()),
                  side(PzTab.insights, PzIcons.insights, 'Insights'),
                ],
              ),
            ),
          ),
          Positioned(
            top: -34 + 12,
            left: 0,
            right: 0,
            child: Center(
              child: Opacity(
                opacity: hideCentre ? 0 : 1,
                child: Semantics(
                  button: true,
                  label: tab != PzTab.home
                      ? 'Home'
                      : (scanning ? 'Close scanner' : 'Scan to pay'),
                  child: GestureDetector(
                    key: const ValueKey('centre'),
                    onTap: onCentre,
                    child: Container(
                      width: 78,
                      height: 78,
                      decoration: BoxDecoration(
                        color: pz.accent,
                        shape: BoxShape.circle,
                        border: Border.all(color: pz.ground, width: 5),
                      ),
                      alignment: Alignment.center,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        transitionBuilder: (c, a) => RotationTransition(
                          turns: Tween(begin: 0.75, end: 1.0).animate(a),
                          child: FadeTransition(opacity: a, child: c),
                        ),
                        child: PzIcon(
                          centreIcon,
                          key: ValueKey(centreIcon),
                          size: 28,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
