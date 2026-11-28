import 'package:material_ui/material_ui.dart';

import '../spike/pay_screen.dart';
import '../spike/scan_screen.dart';
import '../upi/upi_uri.dart';

/// Scan → Pay → Result. Used by the centre Scan button.
Future<void> startScanAndPay(BuildContext context) async {
  final req = await Navigator.push<UpiPayRequest>(
    context,
    MaterialPageRoute(builder: (_) => const ScanScreen()),
  );
  if (req == null || !context.mounted) return;
  await openPay(context, req, req.isMerchant ? 'merchant QR' : 'personal QR');
}

Future<void> openPay(BuildContext context, UpiPayRequest req, String kind) =>
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PayScreen(request: req, source: kind),
      ),
    );
