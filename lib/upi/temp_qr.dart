import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:qr/qr.dart';

/// For QRs paid by hand: a clean copy of the scanned code is saved as the
/// newest photo just before the UPI app opens, so he can pick it from the
/// UPI app's gallery scan instead of typing (Afsal, Dec 3). It is deleted
/// when he is back and answers "Did it go through?", and any copy left over
/// is deleted the next time Pause opens. Android 10 and newer only.
class TempQr {
  static const _ch = MethodChannel('upi_spend_tracker/upi');

  /// Saves [code] as a QR image. Never throws; false when not saved.
  static Future<bool> save(String code) async {
    try {
      final png = await render(code);
      return await _ch.invokeMethod<bool>('saveTempQr', {'png': png}) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Deletes the saved copy, if any. Never throws.
  static Future<void> delete() async {
    try {
      await _ch.invokeMethod<void>('deleteTempQr');
    } catch (_) {}
  }

  /// A black-on-white PNG of [code] with a 4-module quiet zone.
  static Future<Uint8List> render(String code, {int scale = 12}) async {
    final qr = QrImage(QrCode(payload: QrPayload.fromString(code)));
    final n = qr.moduleCount;
    final size = (n + 8) * scale;
    final rec = ui.PictureRecorder();
    final c = ui.Canvas(rec);
    c.drawRect(
      ui.Rect.fromLTWH(0, 0, size.toDouble(), size.toDouble()),
      ui.Paint()..color = const ui.Color(0xFFFFFFFF),
    );
    final dark = ui.Paint()..color = const ui.Color(0xFF000000);
    for (var r = 0; r < n; r++) {
      for (var col = 0; col < n; col++) {
        if (!qr.isDark(r, col)) continue;
        c.drawRect(
          ui.Rect.fromLTWH(
            ((col + 4) * scale).toDouble(),
            ((r + 4) * scale).toDouble(),
            scale.toDouble(),
            scale.toDouble(),
          ),
          dark,
        );
      }
    }
    final img = await rec.endRecording().toImage(size, size);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }
}
