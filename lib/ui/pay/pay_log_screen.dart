import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../widgets/common.dart';

/// Every handoff to a UPI app (long-press Pay → Payment log), newest first.
/// Long-press any entry to copy the whole log, to paste to Claude.
class PayLogScreen extends StatelessWidget {
  const PayLogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final log = s.payLog;

    Future<void> copyAll() async {
      await Clipboard.setData(
        ClipboardData(text: log.map((e) => e.text).join('\n\n')),
      );
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Log copied')));
      }
    }

    return Scaffold(
      backgroundColor: pz.ground,
      body: Column(
        children: [
          PzHeader(balance: s.balance, leading: const PzBackRow()),
          Expanded(
            child: PzRise(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  for (final e in log) ...[
                    GestureDetector(
                      onLongPress: copyAll,
                      child: PzCard(
                        padding: const EdgeInsets.all(14),
                        child: Text(e.text, style: inter(13, c: pz.text)),
                      ),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
