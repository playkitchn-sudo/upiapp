import 'package:material_ui/material_ui.dart';

import '../categories/category_store.dart';
import '../upi/upi_response.dart';
import 'test_log.dart';

/// Shows what the UPI app reported, then asks what really happened so the
/// log captures both.
class ResultScreen extends StatefulWidget {
  const ResultScreen({super.key, required this.entry, this.response});
  final TestEntry entry;
  final UpiResponse? response;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  bool _saved = false;

  Future<void> _answer(bool? paid) async {
    if (_saved) return;
    _saved = true;
    widget.entry.userSaysPaid = paid;
    final cat = widget.entry.categoryId;
    if (cat != null && paid == true) {
      await CategoryStore.recordUse(cat);
    }
    await TestLog.add(widget.entry);
    await TestLog.setPending(null);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.entry;
    final t = Theme.of(context);
    final (
      IconData icon,
      Color color,
      String title,
    ) = switch (widget.response?.outcome) {
      UpiOutcome.success => (
        Icons.check_circle,
        Colors.green,
        'UPI app says: success',
      ),
      UpiOutcome.failure => (Icons.cancel, Colors.red, 'UPI app says: failed'),
      UpiOutcome.pending => (
        Icons.hourglass_top,
        Colors.orange,
        'UPI app says: pending',
      ),
      UpiOutcome.cancelled => (
        Icons.undo,
        Colors.grey,
        'Came back with no result',
      ),
      UpiOutcome.unclear => (Icons.help, Colors.orange, 'Result unclear'),
      null => (Icons.error, Colors.red, 'The UPI app did not open'),
    };
    return PopScope(
      canPop: _saved,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Result'),
          automaticallyImplyLeading: false,
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Icon(icon, color: color, size: 72),
            const SizedBox(height: 8),
            Text(
              title,
              style: t.textTheme.headlineSmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            SelectableText(
              e.toReport(),
              style: t.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
            ),
            const SizedBox(height: 24),
            Text(
              'Did money actually leave your account?',
              style: t.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text(
              'Check your bank or UPI app history if unsure. This is what tells us whether the reported result can be trusted.',
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: () => _answer(true),
                    child: const Text('Yes'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.tonal(
                    onPressed: () => _answer(false),
                    child: const Text('No'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _answer(null),
                    child: const Text('Not sure'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
