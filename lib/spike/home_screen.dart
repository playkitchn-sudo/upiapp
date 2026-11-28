import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../upi/upi_uri.dart';
import 'pay_screen.dart';
import 'scan_screen.dart';
import 'test_log.dart';

/// Handoff test build: scan, hand off to PhonePe/BHIM, log what comes back.
class SpikeHomeScreen extends StatefulWidget {
  const SpikeHomeScreen({super.key});

  @override
  State<SpikeHomeScreen> createState() => _SpikeHomeScreenState();
}

class _SpikeHomeScreenState extends State<SpikeHomeScreen> {
  final _vpa = TextEditingController();
  List<TestEntry> _log = const [];

  @override
  void initState() {
    super.initState();
    _refresh().then((_) => _checkPending());
  }

  Future<void> _refresh() async {
    final log = await TestLog.load();
    if (mounted) setState(() => _log = log);
  }

  /// The app was closed while a UPI app was open: ask what happened.
  Future<void> _checkPending() async {
    final p = await TestLog.pending();
    if (p == null || !mounted) return;
    final paid = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('Did the payment go through?'),
        content: Text(
          'The app closed while ${p.app} was open for '
          '₹${(p.amountPaise / 100).toStringAsFixed(2)} to ${p.payee}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('No'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Yes'),
          ),
        ],
      ),
    );
    p
      ..outcome = 'app closed during handoff'
      ..userSaysPaid = paid;
    await TestLog.add(p);
    await TestLog.setPending(null);
    await _refresh();
  }

  Future<void> _openPay(UpiPayRequest req, String kind) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PayScreen(request: req, source: kind),
      ),
    );
    await _refresh();
  }

  Future<void> _scan() async {
    final req = await Navigator.push<UpiPayRequest>(
      context,
      MaterialPageRoute(builder: (_) => const ScanScreen()),
    );
    if (req == null || !mounted) return;
    await _openPay(req, req.isMerchant ? 'merchant QR' : 'personal QR');
  }

  Future<void> _typed() async {
    final UpiPayRequest req;
    try {
      req = UpiPayRequest.manual(_vpa.text);
    } on UpiParseException catch (e) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
      return;
    }
    await _openPay(req, 'typed UPI ID');
  }

  Future<void> _copy() async {
    final text = _log.map((e) => e.toReport()).join('\n');
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Test log copied. Paste it in the project thread.'),
      ),
    );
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
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('UPI handoff test'),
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
          SizedBox(
            height: 96,
            child: FilledButton.icon(
              onPressed: _scan,
              icon: const Icon(Icons.qr_code_scanner, size: 36),
              label: const Text('Scan UPI QR', style: TextStyle(fontSize: 20)),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _vpa,
                  decoration: const InputDecoration(
                    labelText: 'Pay to UPI ID',
                    hintText: 'name@bank',
                    border: OutlineInputBorder(),
                  ),
                  keyboardType: TextInputType.emailAddress,
                  autocorrect: false,
                  onSubmitted: (_) => _typed(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                onPressed: _typed,
                icon: const Icon(Icons.arrow_forward),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Test log (${_log.length})', style: t.textTheme.titleMedium),
          const SizedBox(height: 8),
          if (_log.isEmpty)
            const Text('No attempts yet. Each payment you try is logged here.'),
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
