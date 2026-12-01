import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import 'common.dart';
import 'icons.dart';

/// One choice in a tile grid: a category, investment kind, person or source.
class TileItem {
  const TileItem({
    required this.id,
    required this.label,
    this.icon,
    this.initials,
    this.sub,
  });
  final String id;
  final String label;
  final String? icon;

  /// Shown in a gold-ring avatar instead of an icon (people).
  final String? initials;

  /// Small muted line under the label (amount owed).
  final String? sub;
}

/// A category tile: springy pop when chosen, press to 94%.
class PzTile extends StatefulWidget {
  const PzTile({
    super.key,
    required this.item,
    required this.selected,
    required this.onTap,
    this.removable = false,
    this.onRemove,
    this.height = 80,
  });
  final TileItem item;
  final bool selected;
  final VoidCallback onTap;
  final bool removable;
  final VoidCallback? onRemove;
  final double height;

  @override
  State<PzTile> createState() => _PzTileState();
}

class _PzTileState extends State<PzTile> with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 480),
    value: 1,
  );

  @override
  void didUpdateWidget(PzTile old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) _pop.forward(from: 0);
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  // tile 0.9 → 1.045 → 1 over 0.42 s
  double _tileScale(double t) {
    final p = (t * 480 / 420).clamp(0.0, 1.0);
    if (p < 0.55)
      return 0.9 + (1.045 - 0.9) * Curves.easeOut.transform(p / 0.55);
    return 1.045 + (1 - 1.045) * Curves.easeInOut.transform((p - 0.55) / 0.45);
  }

  // icon .55 / −14° → 1.14 / 3° → 1 / 0°
  (double, double) _icon(double t) {
    if (t < 0.6) {
      final q = Curves.easeOut.transform(t / 0.6);
      return (0.55 + (1.14 - 0.55) * q, -14 + 17 * q);
    }
    final q = Curves.easeInOut.transform((t - 0.6) / 0.4);
    return (1.14 + (1 - 1.14) * q, 3 - 3 * q);
  }

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    final sel = widget.selected;
    final it = widget.item;
    Widget glyph;
    if (it.initials != null) {
      glyph = PzAvatar(it.label, size: 34, ring: true);
    } else {
      glyph = Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: sel ? pz.card : pz.chipGround,
          shape: BoxShape.circle,
        ),
        alignment: Alignment.center,
        child: PzIcon(
          PzIcons.byKey[it.icon] ?? it.icon ?? PzIcons.custom,
          size: 17,
          color: sel ? pz.accentInk : pz.text,
        ),
      );
    }
    return Pressable(
      onTap: widget.removable ? widget.onRemove : widget.onTap,
      child: AnimatedBuilder(
        animation: _pop,
        builder: (_, child) {
          final t = _pop.value;
          final (s, r) = _icon(t);
          return Transform.scale(
            scale: sel ? _tileScale(t) : 1,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 250),
              height: widget.height,
              decoration: BoxDecoration(
                color: sel ? pz.selFill : Colors.transparent,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: sel ? pz.selLine : Colors.transparent,
                  width: 1.5,
                ),
              ),
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Top-aligned with a fixed-size glyph box, so every circle
                  // sits on one line whatever the name or amount below it.
                  Align(
                    alignment: Alignment.topCenter,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(height: 8),
                        Transform.rotate(
                          angle: sel ? r * math.pi / 180 : 0,
                          child: Transform.scale(
                            scale: sel ? s : 1,
                            child: SizedBox(
                              width: 36,
                              height: 36,
                              child: Center(child: glyph),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: Text(
                            it.label,
                            maxLines: it.sub == null ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: inter(
                              11,
                              w: sel ? FontWeight.w600 : FontWeight.w500,
                              c: sel ? pz.accentInk : pz.text,
                              h: 13,
                            ),
                          ),
                        ),
                        if (it.sub != null)
                          Text(
                            it.sub!,
                            maxLines: 1,
                            style: inter(11, c: pz.muted),
                          ),
                      ],
                    ),
                  ),
                  if (widget.removable)
                    Positioned(
                      top: 4,
                      right: 4,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: pz.accent,
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: const PzIcon(
                          PzIcons.minus,
                          size: 12,
                          color: Colors.white,
                          stroke: 2.4,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A 4-column grid of tiles in a fixed-height box that scrolls vertically and
/// stops anywhere. Tiles fade up in a cascade when [cascadeKey] changes.
class TileGrid extends StatelessWidget {
  const TileGrid({
    super.key,
    required this.items,
    required this.selectedId,
    required this.onPick,
    this.height = 172,
    this.editing = false,
    this.onRemove,
    this.trailing,
    this.cascadeKey,
    this.scrollable = true,
  });
  final List<TileItem> items;
  final String? selectedId;
  final ValueChanged<String> onPick;
  final double height;
  final bool editing;
  final ValueChanged<String>? onRemove;

  /// The last tile ("Add / Edit" or "New category").
  final Widget? trailing;
  final Object? cascadeKey;
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      for (var i = 0; i < items.length; i++)
        _Cascade(
          key: ValueKey('${cascadeKey ?? ''}-${items[i].id}'),
          index: i,
          child: PzTile(
            item: items[i],
            selected: !editing && items[i].id == selectedId,
            removable: editing,
            onRemove: () => onRemove?.call(items[i].id),
            onTap: () => onPick(items[i].id),
          ),
        ),
      if (trailing != null)
        _Cascade(
          key: ValueKey('${cascadeKey ?? ''}-trail'),
          index: items.length,
          child: trailing!,
        ),
    ];
    final grid = GridView.count(
      crossAxisCount: 4,
      mainAxisSpacing: 6,
      crossAxisSpacing: 6,
      mainAxisExtent: 80,
      padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
      shrinkWrap: !scrollable,
      physics: scrollable
          ? const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics())
          : const NeverScrollableScrollPhysics(),
      children: children,
    );
    return scrollable ? SizedBox(height: height, child: grid) : grid;
  }
}

class _Cascade extends StatelessWidget {
  const _Cascade({super.key, required this.index, required this.child});
  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final delay = 26 * index;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 500 + delay),
      curve: Interval(delay / (500 + delay), 1, curve: pzEase),
      builder: (_, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 10 * (1 - t)), child: c),
      ),
      child: child,
    );
  }
}

/// Plain tile with a plus, for "Add / Edit" and "New category".
class AddTile extends StatelessWidget {
  const AddTile({super.key, required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return Pressable(
      onTap: onTap,
      child: SizedBox(
        height: 80,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: pz.line, width: 1.5),
              ),
              alignment: Alignment.center,
              child: PzIcon(PzIcons.add, size: 17, color: pz.muted),
            ),
            const SizedBox(height: 5),
            Text(
              label,
              textAlign: TextAlign.center,
              style: inter(11, w: FontWeight.w500, c: pz.muted, h: 13),
            ),
          ],
        ),
      ),
    );
  }
}

/// Segmented choice with one rose highlight that slides (slow-fast-slow,
/// 0.5 s, no bounce) to the chosen option.
class SlideSegment extends StatelessWidget {
  const SlideSegment({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
    this.height = 40,
  });
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final double height;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: pz.card,
        borderRadius: BorderRadius.circular(4),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          const gap = 4.0;
          final w = (box.maxWidth - gap * (labels.length - 1)) / labels.length;
          return SizedBox(
            height: height,
            child: Stack(
              children: [
                AnimatedPositioned(
                  duration: const Duration(milliseconds: 500),
                  curve: pzEase,
                  left: index * (w + gap),
                  top: 0,
                  width: w,
                  height: height,
                  child: Container(
                    decoration: BoxDecoration(
                      color: pz.selFill,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: pz.selLine, width: 1.5),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < labels.length; i++) ...[
                      if (i > 0) const SizedBox(width: gap),
                      SizedBox(
                        width: w,
                        height: height,
                        child: Semantics(
                          selected: i == index,
                          button: true,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onChanged(i),
                            child: Center(
                              child: AnimatedDefaultTextStyle(
                                duration: const Duration(milliseconds: 350),
                                style: inter(
                                  14,
                                  w: i == index
                                      ? FontWeight.w600
                                      : FontWeight.w500,
                                  c: i == index ? pz.accentInk : pz.text,
                                ),
                                // Four types on a narrow phone: shrink
                                // rather than wrap or clip.
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                  ),
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(labels[i], maxLines: 1),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
