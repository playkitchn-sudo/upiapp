import 'package:material_ui/material_ui.dart';
import 'package:path_parsing/path_parsing.dart';

/// Stroke icons from the design canvas (24×24, round caps), drawn from their
/// SVG path data so the app matches the mockups exactly.
class PzIcons {
  static const food =
      'M4 8h13v5a5 5 0 0 1-5 5H9a5 5 0 0 1-5-5z M17 10h2a2 2 0 0 1 0 4h-2 M8 3v2 M12 3v2';
  static const transport =
      'M7 3h10a2 2 0 0 1 2 2v12H5V5a2 2 0 0 1 2-2z M5 11h14 M8 21v-4 M16 21v-4';
  static const bills = 'M13 2 4 14h7l-1 8 9-12h-7z';
  static const shopping = 'M6 8h12l-1 13H7z M9 8a3 3 0 0 1 6 0';
  static const health =
      'M20.8 5.6a5 5 0 0 0-7.1 0L12 7.3l-1.7-1.7a5 5 0 0 0-7.1 7.1L12 21.5l8.8-8.8a5 5 0 0 0 0-7.1z';
  static const care = 'M9 2h6v4H9z M7 6h10v15H7z M10 11h4';
  static const ent =
      'M5 6h14a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2z M10 10l5 3-5 3z';
  static const edu =
      'M2 4h7a3 3 0 0 1 3 3v13a2 2 0 0 0-2-2H2z M22 4h-7a3 3 0 0 0-3 3v13a2 2 0 0 1 2-2h8z';
  static const gift =
      'M3 8h18v4H3z M5 12h14v9H5z M12 8v13 M12 8c-2-4-6-4-6-1s6 1 6 1 M12 8c2-4 6-4 6-1s-6 1-6 1';
  static const fees =
      'M19 5 5 19 M5 7a2 2 0 1 0 4 0a2 2 0 1 0-4 0 M15 17a2 2 0 1 0 4 0a2 2 0 1 0-4 0';
  static const misc = 'M5 12h.01 M12 12h.01 M19 12h.01';
  static const sip =
      'M17 2l4 4-4 4 M3 11V9a4 4 0 0 1 4-4h14 M7 22l-4-4 4-4 M21 13v2a4 4 0 0 1-4 4H3';
  static const stocks = 'M3 17l6-6 4 4 8-8 M14 7h7v7';
  static const crypto = 'M12 2l9 5v10l-9 5-9-5V7z';
  static const gold = 'M3 19h18l-2-6H5z M8 13l1-5h6l1 5';
  static const custom = 'M20 12 12 20 4 12V4h8z M8 8h.01';
  static const add = 'M12 5v14 M5 12h14';
  static const minus = 'M5 12h14';
  static const scan =
      'M3 7V5a2 2 0 0 1 2-2h2 M17 3h2a2 2 0 0 1 2 2v2 M21 17v2a2 2 0 0 1-2 2h-2 M7 21H5a2 2 0 0 1-2-2v-2 M7 12h10';
  static const at =
      'M8 12a4 4 0 1 0 8 0a4 4 0 1 0-8 0 M16 8v5a3 3 0 0 0 6 0v-1a10 10 0 1 0-4 8';
  static const correct = 'M21 12a9 9 0 1 1-3-6.7L21 8 M21 3v5h-5';
  static const chevronRight = 'm9 18 6-6-6-6';
  static const chevronDown = 'm6 9 6 6 6-6';
  static const chevronLeft = 'm15 18-6-6 6-6';
  static const close = 'M18 6 6 18 M6 6l12 12';
  static const torch = 'M6 2h12v5l-3 4v11H9V11L6 7z M6 7h12 M12 14v3';
  static const history =
      'M8 6h13 M8 12h13 M8 18h13 M3 6h.01 M3 12h.01 M3 18h.01';
  static const insights = 'M3 3v18h18 M8 16v-4 M13 16V8 M18 16v-7';
  static const home = 'M3 11.5 12 4l9 7.5 M5.5 9.5V20h4.5v-6h4v6h4.5V9.5';
  static const pencil = 'M12 20h9 M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4z';
  static const search = 'M4 11a7 7 0 1 0 14 0a7 7 0 1 0-14 0 M20 20l-3.5-3.5';
  static const check = 'M5 12.5l4.5 4.5L19 7.5';
  static const salary = 'M3 7h18v12H3z M3 11h18 M7 15h3';
  static const received = 'M12 4v12 M6 10l6 6 6-6 M5 20h14';
  static const cash =
      'M2 7h20v10H2z M12 9.5a2.5 2.5 0 1 0 0 5a2.5 2.5 0 1 0 0-5 M6 12h.01 M18 12h.01';
  static const repay = 'M3 12a9 9 0 1 0 3-6.7L3 8 M3 3v5h5';

  static const eye =
      'M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12z M9 12a3 3 0 1 0 6 0a3 3 0 1 0-6 0';
  static const eyeOff =
      'M3 3l18 18 M10.6 5.1A10 10 0 0 1 12 5c6.5 0 10 7 10 7a17 17 0 0 1-3.2 4.2 M6.6 6.6C3.7 8.4 2 12 2 12s3.5 7 10 7a9.6 9.6 0 0 0 5.4-1.6 M9.9 9.9a3 3 0 0 0 4.2 4.2';
  static const borrow = 'M12 3v10 M8 9l4 4 4-4 M4 15v5h16v-5';
  static const bank =
      'M3 10 12 4l9 6 M5 10v8 M9.7 10v8 M14.3 10v8 M19 10v8 M3 20h18';
  static const gallery = 'M4 5h16v14H4z M4 16l5-5 4 4 2-2 5 5 M15 9h.01';
  static const byKey = {
    'food': food,
    'transport': transport,
    'bills': bills,
    'shopping': shopping,
    'health': health,
    'care': care,
    'ent': ent,
    'edu': edu,
    'gift': gift,
    'fees': fees,
    'misc': misc,
    'cash': cash,
    'sip': sip,
    'stocks': stocks,
    'crypto': crypto,
    'gold': gold,
    'custom': custom,
  };
}

class _PathBuilder extends PathProxy {
  final Path path = Path();
  @override
  void close() => path.close();
  @override
  void cubicTo(
    double x1,
    double y1,
    double x2,
    double y2,
    double x3,
    double y3,
  ) => path.cubicTo(x1, y1, x2, y2, x3, y3);
  @override
  void lineTo(double x, double y) => path.lineTo(x, y);
  @override
  void moveTo(double x, double y) => path.moveTo(x, y);
}

final Map<String, Path> _cache = {};

Path _parse(String d) => _cache.putIfAbsent(d, () {
  final b = _PathBuilder();
  writeSvgPathDataToPath(d, b);
  return b.path;
});

class PzIcon extends StatelessWidget {
  const PzIcon(
    this.d, {
    super.key,
    this.size = 22,
    this.color,
    this.stroke = 1.8,
  });
  final String d;
  final double size;
  final Color? color;
  final double stroke;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(
      painter: _IconPainter(
        d,
        color ?? DefaultTextStyle.of(context).style.color ?? Colors.black,
        stroke,
      ),
    ),
  );
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.d, this.color, this.stroke);
  final String d;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    canvas.drawPath(
      _parse(d),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_IconPainter o) =>
      o.d != d || o.color != color || o.stroke != stroke;
}
