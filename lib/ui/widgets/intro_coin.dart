import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import 'icons.dart';

/// Opening on a fresh start (Afsal, Dec 3): the maroon splash with the ₹
/// coin in the centre; the coin drops straight down onto the scan button,
/// spinning once as it falls, bounces twice and settles, then its rim and ₹
/// give way to the scan corners. Taps pass through; [onDone] removes it.
class IntroCoin extends StatefulWidget {
  const IntroCoin({super.key, required this.navHeight, required this.onDone});

  /// Height of the bottom bar, safe area included; the coin lands on its
  /// centre button.
  final double navHeight;
  final VoidCallback onDone;

  @override
  State<IntroCoin> createState() => _IntroCoinState();
}

class _IntroCoinState extends State<IntroCoin>
    with SingleTickerProviderStateMixin {
  static const _total = Duration(milliseconds: 2050);
  late final _c = AnimationController(vsync: this, duration: _total)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) widget.onDone();
    })
    ..forward();

  // Fractions of the whole run.
  static const _fallStart = 0.25 / 2.05;
  static const _fallEnd = 1.5 / 2.05;
  static const _morphStart = 1.5 / 2.05;
  static const _morphEnd = 1.85 / 2.05;

  /// Drop with two bounces: 0 = centre of the screen, 1 = on the button.
  static final _drop = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(begin: 0.0, end: 1.0).chain(CurveTween(curve: _fallIn)),
      weight: 46,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 0.82).chain(CurveTween(curve: _riseOut)),
      weight: 17,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 0.82, end: 1.0).chain(CurveTween(curve: _fallIn)),
      weight: 14,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 1.0, end: 0.94).chain(CurveTween(curve: _riseOut)),
      weight: 9,
    ),
    TweenSequenceItem(
      tween: Tween(begin: 0.94, end: 1.0).chain(CurveTween(curve: _fallIn)),
      weight: 8,
    ),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 6),
  ]);
  static const _fallIn = Cubic(0.5, 0, 0.9, 0.4);
  static const _riseOut = Cubic(0.1, 0.6, 0.5, 1);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  double _part(double t, double a, double b) =>
      ((t - a) / (b - a)).clamp(0.0, 1.0);

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, box) {
          final h = box.maxHeight;
          final startY = h / 2;
          // Centre button: 78 tall, its top 22 above the bar.
          final endY = h - widget.navHeight - 22 + 39;
          return AnimatedBuilder(
            animation: _c,
            builder: (context, _) {
              final t = _c.value;
              final fall = _part(t, _fallStart, _fallEnd);
              final drop = _drop.transform(fall);
              final firstFall = _part(fall, 0, 0.46);
              final shrink = _fallIn.transform(firstFall);
              final morph = Curves.easeOut.transform(
                _part(t, _morphStart, _morphEnd),
              );
              final veil = 1 - Curves.easeOut.transform(_part(t, 0.12, 0.41));
              final face = 140 + (68 - 140) * shrink;
              final y = startY + (endY - startY) * drop;
              final spin = Curves.easeInOut.transform(firstFall) * 2 * math.pi;
              final ring = (5 * face / 68) * (1 - morph);
              return Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(color: pz.header.withValues(alpha: veil)),
                  ),
                  Positioned(
                    left: box.maxWidth / 2 - face / 2 - 5 * morph,
                    top: y - face / 2 - 5 * morph,
                    child: Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0025)
                        ..rotateY(spin),
                      child: Container(
                        key: const ValueKey('intro-coin'),
                        width: face + 10 * morph,
                        height: face + 10 * morph,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: pz.accent,
                          border: morph > 0
                              ? Border.all(color: pz.ground, width: 5 * morph)
                              : null,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(
                                alpha: 0.3 * (1 - morph),
                              ),
                              blurRadius: 26,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        foregroundDecoration: ring > 0.1
                            ? BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: pz.gold, width: ring),
                              )
                            : null,
                        alignment: Alignment.center,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Opacity(
                              opacity: 1 - morph,
                              child: Transform.scale(
                                scale: 1 - 0.6 * morph,
                                child: Text(
                                  '₹',
                                  style: fraunces(
                                    face * 0.52,
                                    w: FontWeight.w600,
                                    c: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                            Opacity(
                              opacity: morph,
                              child: Transform.scale(
                                scale: 0.6 + 0.4 * morph,
                                child: const PzIcon(
                                  PzIcons.scan,
                                  size: 28,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
