import 'package:material_ui/material_ui.dart';

import '../categories/category_picker.dart';
import '../upi/upi_channel.dart';
import '../upi/upi_response.dart';
import '../upi/upi_uri.dart';
import 'result_screen.dart';
import 'test_log.dart';

class PayScreen extends StatefulWidget {
  const PayScreen({super.key, required this.request, required this.source});
  final UpiPayRequest request;
  final String source;

  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> {
  late final TextEditingController _amount = TextEditingController(
    text: widget.request.amountPaise == null
        ? ''
        : paiseToRupeeString(widget.request.amountPaise!),
  );
  final _note = TextEditingController();
  late String _kind = widget.source;
  String? _categoryId;
  Set<String> _installed = {};
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    UpiChannel.installedApps()
        .then((apps) {
          if (mounted) {
            setState(() => _installed = apps.map((a) => a.package).toSet());
          }
        })
        .catchError((_) {});
  }

  Future<void> _pay(UpiApp? app) async {
    if (_busy) return; // no double-tap
    final paise = widget.request.amountPaise ?? rupeesToPaise(_amount.text);
    if (paise == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter an amount, e.g. 1 or 10.50')),
      );
      return;
    }
    setState(() => _busy = true);
    final uri = widget.request.buildUri(amountPaise: paise, note: _note.text);
    final entry = TestEntry(
      at: DateTime.now(),
      app: app?.name ?? 'Chooser',
      payee: widget.request.payeeName == null
          ? widget.request.payeeVpa
          : '${widget.request.payeeName} <${widget.request.payeeVpa}>',
      payeeKind: _kind,
      amountPaise: paise,
      amountLocked: widget.request.amountLocked,
      categoryId: _categoryId,
      uri: uri,
    );
    await TestLog.setPending(entry);
    UpiResponse? response;
    try {
      response = await UpiChannel.pay(uri, package: app?.package);
      entry
        ..resultCode = response.resultCode
        ..outcome = response.outcome.name
        ..raw = response.raw
        ..extras = response.extras;
    } on UpiLaunchException catch (e) {
      entry
        ..error = '${e.code}: ${e.message}'
        ..outcome = 'did not open';
    }
    if (!mounted) return;
    await Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => ResultScreen(entry: entry, response: response),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    final t = Theme.of(context);
    Widget payButton(UpiApp app) {
      final installed = _installed.isEmpty || _installed.contains(app.package);
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SizedBox(
          height: 56,
          child: FilledButton(
            onPressed: _busy || !installed ? null : () => _pay(app),
            child: Text(
              installed ? 'Pay with ${app.name}' : '${app.name} not installed',
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Pay')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(r.payeeName ?? 'Unknown name', style: t.textTheme.headlineSmall),
          SelectableText(r.payeeVpa, style: t.textTheme.bodyLarge),
          const SizedBox(height: 4),
          Wrap(
            spacing: 8,
            children: [
              if (r.isMerchant)
                Chip(label: Text('Merchant code ${r.extra['mc']}')),
              if (r.isSigned) const Chip(label: Text('Signed QR')),
              if (r.amountLocked) const Chip(label: Text('Amount set by QR')),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _amount,
            enabled: !r.amountLocked,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Amount (₹)',
              helperText: r.amountLocked
                  ? 'Locked: the QR code sets the amount'
                  : 'Use ₹1 for testing',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            enabled: !r.isSigned,
            maxLength: 50,
            decoration: InputDecoration(
              labelText: 'Note (optional)',
              helperText: r.isSigned ? 'Signed codes cannot be changed' : null,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Text('Category', style: t.textTheme.labelLarge),
          const SizedBox(height: 8),
          CategoryPicker(
            selectedId: _categoryId,
            onChanged: (id) => setState(() => _categoryId = id),
          ),
          const SizedBox(height: 16),
          Text('This payee is a', style: t.textTheme.labelLarge),
          const SizedBox(height: 4),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'merchant QR', label: Text('Shop')),
              ButtonSegment(value: 'personal QR', label: Text('Person')),
              ButtonSegment(value: 'typed UPI ID', label: Text('Typed ID')),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() => _kind = s.first),
          ),
          const SizedBox(height: 24),
          payButton(UpiApp.phonePe),
          payButton(UpiApp.bhim),
          OutlinedButton(
            onPressed: _busy ? null : () => _pay(null),
            child: const Text('Pick another UPI app'),
          ),
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
  }
}
