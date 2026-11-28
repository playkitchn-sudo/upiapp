import 'package:material_ui/material_ui.dart';

import '../spike/history_screen.dart';
import '../spike/home_screen.dart';
import '../spike/insights_screen.dart';
import 'pay_flow.dart';

enum AppTab { home, history, insights }

/// Three-item bottom bar: History on the left, Scan in the centre,
/// Insights on the right. Home is the starting screen; tapping the open tab
/// again, or Back, returns to it.
class AppShell extends StatefulWidget {
  const AppShell({super.key});

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppTab _tab = AppTab.home;

  void _select(AppTab t) => setState(() => _tab = _tab == t ? AppTab.home : t);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    Widget item(AppTab t, IconData icon, IconData activeIcon, String label) {
      final on = _tab == t;
      final color = on ? cs.primary : cs.onSurfaceVariant;
      return Expanded(
        child: InkResponse(
          key: ValueKey('tab-${t.name}'),
          onTap: () => _select(t),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(on ? activeIcon : icon, color: color),
              const SizedBox(height: 2),
              Text(label, style: TextStyle(fontSize: 12, color: color)),
            ],
          ),
        ),
      );
    }

    return PopScope(
      canPop: _tab == AppTab.home,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _tab = AppTab.home);
      },
      child: Scaffold(
        body: IndexedStack(
          index: _tab.index,
          children: const [
            SpikeHomeScreen(),
            HistoryScreen(),
            InsightsScreen(),
          ],
        ),
        floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
        floatingActionButton: SizedBox(
          width: 68,
          height: 68,
          child: FloatingActionButton(
            key: const ValueKey('scan'),
            tooltip: 'Scan',
            shape: const CircleBorder(),
            onPressed: () => startScanAndPay(context),
            child: const Icon(Icons.qr_code_scanner, size: 32),
          ),
        ),
        bottomNavigationBar: BottomAppBar(
          shape: const CircularNotchedRectangle(),
          notchMargin: 8,
          height: 68,
          child: Row(
            children: [
              item(
                AppTab.history,
                Icons.receipt_long_outlined,
                Icons.receipt_long,
                'History',
              ),
              const SizedBox(width: 84),
              item(
                AppTab.insights,
                Icons.insights_outlined,
                Icons.insights,
                'Insights',
              ),
            ],
          ),
        ),
      ),
    );
  }
}
