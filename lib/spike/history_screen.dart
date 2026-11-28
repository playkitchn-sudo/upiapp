import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'test_log.dart';

/// History (spec screen 5). For now it shows the handoff test log.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<TestEntry> _log = const [];

  @override
  void initState() {
    super.initState();
    TestLog.changes.addListener(_refresh);
    _refresh();
  }

  Future<void> _refresh() async {
    final log = await TestLog.load();
    if (mounted) setState(() => _log = log);
  }

  @override
  void dispose() {
    TestLog.changes.removeListener(_refresh);
    super.dispose();
  }

  Future<void> _copy() async {
    final text = _log.map((e) => e.toReport()).join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Copied')));
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Clear the test log?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await TestLog.clear();
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('History'),
        actions: [
          IconButton(
            onPressed: _log.isEmpty ? null : _copy,
            icon: const Icon(Icons.copy),
            tooltip: 'Copy log',
          ),
          IconButton(
            onPressed: _log.isEmpty ? null : _clear,
            icon: const Icon(Icons.delete_outline),
            tooltip: 'Clear log',
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          for (final e in _log)
            Card(
              child: ListTile(
                title: Text(
                  '${e.app} · ₹${(e.amountPaise / 100).toStringAsFixed(2)} · ${e.payeeKind}',
                ),
                subtitle: Text(
                  '${e.payee}\n${e.outcome ?? e.error ?? '-'}'
                  '${e.userSaysPaid == null ? '' : ' · you said ${e.userSaysPaid! ? 'paid' : 'not paid'}'}',
                ),
                isThreeLine: true,
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (c) => AlertDialog(
                    content: SingleChildScrollView(
                      child: SelectableText(e.toReport()),
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(c),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
