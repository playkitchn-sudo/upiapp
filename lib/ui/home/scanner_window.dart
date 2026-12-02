import 'dart:async';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../theme/tokens.dart';
import '../../upi/upi_uri.dart';
import '../widgets/icons.dart';
import 'photo_channel.dart';

/// The 300 px camera window that grows in the middle of Home. Gold corners,
/// a sweeping line and a small torch. On a UPI code the corners merge into
/// one glowing gold border and Pay opens by itself (~0.75 s).
class ScannerWindow extends StatefulWidget {
  const ScannerWindow({super.key, required this.onFound, this.camera = true});
  final ValueChanged<UpiPayRequest> onFound;

  /// Off in widget tests, where there is no camera.
  final bool camera;

  @override
  State<ScannerWindow> createState() => _ScannerWindowState();
}

class _ScannerWindowState extends State<ScannerWindow>
    with TickerProviderStateMixin {
  MobileScannerController? _cam;
  late final AnimationController _in = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  )..forward();
  late final AnimationController _sweep = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();
  late final AnimationController _ring = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  bool _found = false;
  bool _torch = false;
  String? _error;
  String? _lastBad;
  Timer? _go;
  Timer? _errTimer;
  Uint8List? _thumb;

  @override
  void initState() {
    super.initState();
    if (widget.camera) {
      _cam = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
      _loadThumb();
    }
  }

  @override
  void dispose() {
    _go?.cancel();
    _errTimer?.cancel();
    _cam?.dispose();
    _in.dispose();
    _sweep.dispose();
    _ring.dispose();
    super.dispose();
  }

  void _detect(BarcodeCapture cap) {
    if (_found) return;
    for (final b in cap.barcodes) {
      final raw = b.rawValue;
      if (raw != null && _try(raw)) return;
    }
  }

  /// True when [raw] is a UPI code and Pay is on its way.
  bool _try(String raw, {bool fromPhoto = false}) {
    try {
      final req = UpiPayRequest.parse(raw);
      setState(() {
        _found = true;
        _error = null;
      });
      _ring.forward();
      _go = Timer(const Duration(milliseconds: 750), () => widget.onFound(req));
      return true;
    } on UpiParseException catch (e) {
      if (raw == _lastBad && !fromPhoto) return false;
      _lastBad = raw;
      _showError(e.message);
      return false;
    }
  }

  void _showError(String message) {
    setState(() => _error = message);
    _errTimer?.cancel();
    _errTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _error = null);
    });
  }

  Future<void> _loadThumb() async {
    final b = await PhotoChannel.latest();
    if (mounted && b != null) setState(() => _thumb = b);
  }

  /// A QR saved on the phone (screenshot, shared image): read the same way
  /// as the camera.
  Future<void> _fromGallery() async {
    final cam = _cam;
    if (cam == null || _found) return;
    // First tap only: ask for photo access so the sticker can show the
    // newest photo next time. The picker opens either way.
    if (_thumb == null && await PhotoChannel.request()) await _loadThumb();
    final f = await FilePicker.pickFile(type: FileType.image);
    final path = f?.path;
    if (path == null || !mounted) return;
    BarcodeCapture? cap;
    try {
      cap = await cam.analyzeImage(path, formats: const [BarcodeFormat.qrCode]);
    } on Object {
      cap = null;
    }
    if (!mounted || _found) return;
    for (final b in cap?.barcodes ?? const <Barcode>[]) {
      final raw = b.rawValue;
      if (raw != null && _try(raw, fromPhoto: true)) return;
    }
    if (_error == null) _showError('No QR code in that photo');
  }

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge([_in, _ring]),
      builder: (_, _) {
        final t = const Cubic(0.2, 0.9, 0.25, 1).transform(_in.value);
        final ring = _ring.value;
        final radius = 150 - 122 * t;
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 300 * (1 - t)),
            child: Transform.scale(
              scale: (0.2 + 0.8 * t) * (_found ? 1 + 0.03 * ring : 1),
              alignment: Alignment.bottomCenter,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 300,
                    height: 300,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(radius),
                      color: Colors.black,
                      boxShadow: [
                        BoxShadow(
                          color: _found
                              ? pz.goldText.withValues(alpha: 0.35 + 0.4 * ring)
                              : Colors.black.withValues(alpha: 0.25),
                          blurRadius: _found ? 28 + 40 * ring : 40,
                          spreadRadius: _found ? 4 * ring : 0,
                          offset: Offset(0, _found ? 0 : 24),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_cam != null)
                          MobileScanner(controller: _cam, onDetect: _detect),
                        AnimatedOpacity(
                          opacity: _found ? 0 : 1,
                          duration: const Duration(milliseconds: 200),
                          child: CustomPaint(painter: _Corners(pz.goldText)),
                        ),
                        if (!_found)
                          AnimatedBuilder(
                            animation: _sweep,
                            builder: (_, _) {
                              final v = Curves.easeInOut.transform(
                                _sweep.value < 0.5
                                    ? _sweep.value * 2
                                    : (1 - _sweep.value) * 2,
                              );
                              return Positioned(
                                left: 40,
                                right: 40,
                                top: 60 + 178 * v,
                                child: Container(
                                  height: 2,
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        pz.goldText.withValues(alpha: 0),
                                        pz.goldText,
                                        pz.goldText.withValues(alpha: 0),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                        if (_found)
                          Opacity(
                            opacity: ring.clamp(0, 1),
                            child: Transform.scale(
                              scale: 1.12 - 0.12 * ring,
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(radius),
                                  border: Border.all(
                                    color: pz.goldText,
                                    width: 3,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        // Says what this camera is for (Afsal, Dec 2).
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 26,
                          child: AnimatedOpacity(
                            opacity: _found ? 0 : 1,
                            duration: const Duration(milliseconds: 200),
                            child: Center(
                              child: Text(
                                'UPI scan',
                                style: inter(
                                  13,
                                  w: FontWeight.w600,
                                  c: pz.goldText,
                                  ls: 1.2,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 14,
                          bottom: 14,
                          child: AnimatedOpacity(
                            opacity: _found ? 0 : 1,
                            duration: const Duration(milliseconds: 200),
                            child: Semantics(
                              button: true,
                              label: 'Photos',
                              child: GestureDetector(
                                key: const ValueKey('scan-gallery'),
                                onTap: _fromGallery,
                                child: Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: Colors.white.withValues(
                                        alpha: 0.8,
                                      ),
                                      width: 1.5,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  clipBehavior: Clip.antiAlias,
                                  child: _thumb == null
                                      ? const PzIcon(
                                          PzIcons.gallery,
                                          size: 20,
                                          color: Colors.white,
                                        )
                                      : Image.memory(
                                          _thumb!,
                                          width: 44,
                                          height: 44,
                                          fit: BoxFit.cover,
                                          gaplessPlayback: true,
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 12,
                          left: 0,
                          right: 0,
                          child: AnimatedOpacity(
                            opacity: _found ? 0 : 1,
                            duration: const Duration(milliseconds: 200),
                            child: Center(
                              child: IconButton(
                                tooltip: 'Torch',
                                onPressed: () {
                                  _cam?.toggleTorch();
                                  setState(() => _torch = !_torch);
                                },
                                icon: PzIcon(
                                  PzIcons.torch,
                                  size: 20,
                                  color: _torch ? pz.goldText : Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 20,
                    child: AnimatedOpacity(
                      opacity: _error == null ? 0 : 1,
                      duration: const Duration(milliseconds: 200),
                      child: Text(
                        _error ?? '',
                        style: inter(14, w: FontWeight.w600, c: pz.accentInk),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _Corners extends CustomPainter {
  _Corners(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    const inset = 36.0, len = 34.0, r = 12.0;
    void corner(Offset o, double dx, double dy) {
      final path = Path()
        ..moveTo(o.dx, o.dy + dy * len)
        ..lineTo(o.dx, o.dy + dy * r)
        ..quadraticBezierTo(o.dx, o.dy, o.dx + dx * r, o.dy)
        ..lineTo(o.dx + dx * len, o.dy);
      canvas.drawPath(path, p);
    }

    corner(const Offset(inset, inset), 1, 1);
    corner(Offset(s.width - inset, inset), -1, 1);
    corner(Offset(inset, s.height - inset), 1, -1);
    corner(Offset(s.width - inset, s.height - inset), -1, -1);
  }

  @override
  bool shouldRepaint(_Corners o) => o.color != color;
}
