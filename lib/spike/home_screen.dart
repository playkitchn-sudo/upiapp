import 'package:material_ui/material_ui.dart';

import '../upi/upi_uri.dart';
import '../shell/pay_flow.dart';
import 'test_log.dart';

/// Home (spec screen 1). For now only the typed UPI ID entry; the balance,
/// budget bar and category totals come with v1.
class SpikeHomeScreen extends StatefulWidget {
  const SpikeHomeScreen({super.key});

  @override
  State<SpikeHomeScreen> createState() => _SpikeHomeScreenState();
}

class _SpikeHomeScreenState extends State<SpikeHomeScreen> {
  final _vpa = TextEditingController();

  @override
  void initState() {
    super.initState();
    _checkPending();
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
          '₹${(p.amountPaise / 100).toStringAsFixed(2)} · ${p.payee}',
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
    await openPay(context, req, 'typed UPI ID');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('UPI Spend Tracker')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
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
        ],
      ),
    );
  }
}
