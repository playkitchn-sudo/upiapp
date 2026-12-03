import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../state/app_state.dart';
import '../profile/profile_screen.dart';

import '../../theme/tokens.dart';
import 'icons.dart';

/// The white 4px card used everywhere.
class PzCard extends StatelessWidget {
  const PzCard({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.onTap,
  });
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    final body = Padding(padding: padding, child: child);
    return Material(
      color: pz.card,
      borderRadius: BorderRadius.circular(4),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? body : InkWell(onTap: onTap, child: body),
    );
  }
}

/// The small gold dot that marks something waiting to be checked.
class PzDot extends StatelessWidget {
  const PzDot({super.key, this.size = 8});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: Pz.of(context).gold,
    ),
  );
}

/// The balance, rolling smoothly (slow-fast-slow, ~0.9 s) whenever it changes.
class RollingAmount extends StatefulWidget {
  const RollingAmount(
    this.paise, {
    super.key,
    required this.style,
    this.duration = const Duration(milliseconds: 900),
  });
  final int paise;
  final TextStyle style;
  final Duration duration;

  @override
  State<RollingAmount> createState() => _RollingAmountState();
}

class _RollingAmountState extends State<RollingAmount>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: widget.duration,
  );
  late int _from = widget.paise;
  late int _to = widget.paise;

  @override
  void didUpdateWidget(RollingAmount old) {
    super.didUpdateWidget(old);
    if (widget.paise != _to) {
      _from = _shown;
      _to = widget.paise;
      _c.forward(from: 0);
    }
  }

  int get _shown {
    final t = Curves.easeInOutCubic.transform(_c.value);
    return (_from + (_to - _from) * t).round();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (_, _) {
      final v = _shown;
      // Whole rupees while rolling, exact figure at rest.
      final text = _c.isAnimating
          ? '₹${groupIndian((v / 100).round())}'
          : (v < 0 ? '−${inr(v)}' : inr(v));
      return Text(text, style: widget.style);
    },
  );
}

/// Maroon header with the lattice pattern and the balance as the hero.
/// [leading] is the logo row on tabs, or back/Cancel on sub-screens.
class PzHeader extends StatelessWidget {
  const PzHeader({
    super.key,
    required this.balance,
    this.leading,
    this.onBalanceTap,
    this.below,
    this.hero,
  });
  final int balance;

  /// Replaces the balance (Setup's first step shows the greeting).
  final Widget? hero;
  final Widget? leading;
  final VoidCallback? onBalanceTap;

  /// Extra content inside the maroon band (Setup's step dots).
  final Widget? below;

  static const double bodyHeight = 184;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    final top = MediaQuery.paddingOf(context).top;
    return Hero(
      tag: 'pz-header',
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Material(
          color: pz.header,
          child: CustomPaint(
            painter: _Lattice(),
            child: Padding(
              padding: EdgeInsets.only(top: top),
              child: SizedBox(
                height: bodyHeight + (below == null ? 0 : 20),
                child: Column(
                  children: [
                    SizedBox(height: 66, child: leading ?? const PzLogoRow()),
                    const SizedBox(height: 18),
                    if (hero != null)
                      SizedBox(height: 72, child: Center(child: hero))
                    else
                      Builder(
                        builder: (context) {
                          final s = context
                              .dependOnInheritedWidgetOfExactType<AppScope>()
                              ?.notifier;
                          final hidden = s?.hideBalance ?? false;
                          final style = inter(
                            52,
                            w: FontWeight.w300,
                            c: Colors.white,
                            h: 60,
                            ls: -1.5,
                          );
                          return SizedBox(
                            width: double.infinity,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: onBalanceTap,
                                  child: Semantics(
                                    button: onBalanceTap != null,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 20,
                                        vertical: 6,
                                      ),
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          hidden
                                              ? FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    '₹ ******',
                                                    maxLines: 1,
                                                    style: style,
                                                  ),
                                                )
                                              : RollingAmount(
                                                  balance,
                                                  style: style,
                                                ),
                                          if (s?.smsCheck != null)
                                            const Positioned(
                                              right: -14,
                                              top: 12,
                                              child: PzDot(size: 9),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                                if (s != null)
                                  Positioned(
                                    right: 8,
                                    child: IconButton(
                                      key: const ValueKey('hide-balance'),
                                      tooltip: hidden
                                          ? 'Show balance'
                                          : 'Hide balance',
                                      onPressed: s.toggleHideBalance,
                                      icon: PzIcon(
                                        hidden ? PzIcons.eyeOff : PzIcons.eye,
                                        size: 20,
                                        color: Colors.white.withValues(
                                          alpha: 0.7,
                                        ),
                                        stroke: 1.8,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    if (hero == null) const _AccountLine(),
                    ?below,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The chosen bank account, small and faded under the balance.
class _AccountLine extends StatelessWidget {
  const _AccountLine();

  @override
  Widget build(BuildContext context) {
    final s = context.dependOnInheritedWidgetOfExactType<AppScope>()?.notifier;
    if (s == null) return const SizedBox.shrink();
    final a = s.account;
    return Text(
      a.type == null ? a.name : '${a.name} · ${a.type}',
      key: const ValueKey('header-account'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: inter(12, c: Colors.white.withValues(alpha: 0.6), ls: 0.3),
    );
  }
}

class PzLogoRow extends StatelessWidget {
  const PzLogoRow({super.key});

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 0),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(9),
            ),
            alignment: Alignment.center,
            child: Text(
              '₹',
              style: fraunces(
                18,
                c: pz.header == Pz.dark.header
                    ? Pz.dark.header
                    : Pz.light.header,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text('Pause', style: fraunces(20, c: Colors.white)),
          const Spacer(),
          if (AppScope.of(context).setupDone)
            Semantics(
              button: true,
              label: 'Profile',
              child: GestureDetector(
                key: const ValueKey('profile'),
                onTap: () =>
                    Navigator.of(context).push(pzRoute(const ProfileScreen())),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white70, width: 1.5),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    PzAvatar.initials(AppScope.of(context).name),
                    style: inter(13, w: FontWeight.w600, c: Colors.white),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Back arrow, and optionally Cancel on the right.
class PzBackRow extends StatelessWidget {
  const PzBackRow({super.key, this.onBack, this.onCancel});
  final VoidCallback? onBack;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(8, 14, 8, 0),
    child: Row(
      children: [
        IconButton(
          tooltip: 'Back',
          onPressed: onBack ?? () => Navigator.maybePop(context),
          icon: const PzIcon(PzIcons.chevronLeft, color: Colors.white),
        ),
        const Spacer(),
        if (onCancel != null)
          TextButton(
            onPressed: onCancel,
            child: Text(
              'Cancel',
              style: inter(15, w: FontWeight.w500, c: Colors.white),
            ),
          ),
      ],
    ),
  );
}

class _Lattice extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.07);
    for (double y = 0; y < size.height; y += 36) {
      for (double x = 0; x < size.width; x += 36) {
        final path = Path()
          ..moveTo(x + 18, y + 2)
          ..lineTo(x + 34, y + 18)
          ..lineTo(x + 18, y + 34)
          ..lineTo(x + 2, y + 18)
          ..close();
        canvas.drawPath(path, p);
        canvas.drawCircle(Offset(x + 18, y + 18), 3, p);
      }
    }
  }

  @override
  bool shouldRepaint(_Lattice oldDelegate) => false;
}

/// Body content fades and slides up as a screen opens (".pzUp").
class PzRise extends StatelessWidget {
  const PzRise({super.key, required this.child, this.delay = 50});
  final Widget child;
  final int delay;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: Duration(milliseconds: 450 + delay),
    curve: Interval(delay / (450 + delay), 1, curve: pzOut),
    builder: (_, t, c) => Opacity(
      opacity: t,
      child: Transform.translate(offset: Offset(0, 36 * (1 - t)), child: c),
    ),
    child: child,
  );
}

/// Route that keeps the header still and lets the body rise in.
Route<T> pzRoute<T>(Widget page) => PageRouteBuilder<T>(
  transitionDuration: const Duration(milliseconds: 380),
  reverseTransitionDuration: const Duration(milliseconds: 300),
  pageBuilder: (_, _, _) => page,
  transitionsBuilder: (_, a, _, child) => FadeTransition(
    opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
    child: child,
  ),
);

/// The one solid maroon button on a screen ("Pay ₹650", "Add ₹X").
class PzPrimaryButton extends StatefulWidget {
  const PzPrimaryButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.onLongPress,
  });
  final Widget child;
  final VoidCallback? onPressed;
  final VoidCallback? onLongPress;

  @override
  State<PzPrimaryButton> createState() => _PzPrimaryButtonState();
}

class _PzPrimaryButtonState extends State<PzPrimaryButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    final on = widget.onPressed != null;
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: on ? 1 : 0.45,
      child: GestureDetector(
        onTapDown: on ? (_) => setState(() => _down = true) : null,
        onTapUp: on ? (_) => setState(() => _down = false) : null,
        onTapCancel: () => setState(() => _down = false),
        onTap: widget.onPressed,
        onLongPress: on ? widget.onLongPress : null,
        child: AnimatedScale(
          scale: _down ? 0.97 : 1,
          duration: const Duration(milliseconds: 150),
          child: Container(
            height: 60,
            decoration: BoxDecoration(
              color: pz.accent,
              borderRadius: BorderRadius.circular(4),
              boxShadow: [
                BoxShadow(
                  color: pz.accent.withValues(alpha: 0.32),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            alignment: Alignment.center,
            child: DefaultTextStyle(
              style: inter(17, w: FontWeight.w600, c: Colors.white),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Small press-to-94% wrapper.
class Pressable extends StatefulWidget {
  const Pressable({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.94,
  });
  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    onTapDown: (_) => setState(() => _down = true),
    onTapUp: (_) => setState(() => _down = false),
    onTapCancel: () => setState(() => _down = false),
    onTap: widget.onTap,
    child: AnimatedScale(
      scale: _down ? widget.scale : 1,
      duration: const Duration(milliseconds: 200),
      curve: const Cubic(0.2, 0.8, 0.2, 1),
      child: widget.child,
    ),
  );
}

/// Initials in a rose circle, with the gold ring for people and payees.
class PzAvatar extends StatelessWidget {
  const PzAvatar(this.name, {super.key, this.size = 38, this.ring = false});
  final String name;
  final double size;
  final bool ring;

  static String initials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'[\s@._-]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return '?';
    if (words.length == 1)
      return words.first
          .substring(0, words.first.length >= 2 ? 2 : 1)
          .toUpperCase();
    return (words[0][0] + words[1][0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: pz.selFill,
        shape: BoxShape.circle,
        border: ring ? Border.all(color: pz.gold, width: 2) : null,
      ),
      alignment: Alignment.center,
      child: Text(
        initials(name),
        style: fraunces(size * 0.36, c: pz.accentInk),
      ),
    );
  }
}

/// Muted small section label ("Your money", "Amount", "From").
class PzLabel extends StatelessWidget {
  const PzLabel(this.text, {super.key, this.padding = EdgeInsets.zero});
  final String text;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Text(
      text,
      style: inter(13, w: FontWeight.w600, c: Pz.of(context).muted),
    ),
  );
}

/// Formats rupees as Indian-grouped while typing ("1,84,502.75"): up to 9
/// rupee digits and 2 paise digits.
class IndianAmountFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = newValue.text.replaceAll(RegExp(r'[^0-9.]'), '');
    final dot = raw.indexOf('.');
    var whole = (dot < 0 ? raw : raw.substring(0, dot)).replaceFirst(
      RegExp(r'^0+(?=\d)'),
      '',
    );
    if (whole.length > 9) whole = whole.substring(0, 9);
    String? frac;
    if (dot >= 0) {
      frac = raw.substring(dot + 1).replaceAll('.', '');
      if (frac.length > 2) frac = frac.substring(0, 2);
      if (whole.isEmpty) whole = '0';
    }
    if (whole.isEmpty) return const TextEditingValue();
    final text = groupIndian(int.parse(whole)) + (frac == null ? '' : '.$frac');
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}

/// Paise from a field formatted by [IndianAmountFormatter]; null if empty.
int? paiseFromField(String text) {
  final t = text.replaceAll(RegExp(r'[^0-9.]'), '');
  if (t.isEmpty || t == '.') return null;
  final parts = t.split('.');
  final whole = int.tryParse(parts[0].isEmpty ? '0' : parts[0]);
  if (whole == null) return null;
  var paise = 0;
  if (parts.length > 1 && parts[1].isNotEmpty) {
    final f = parts[1].length > 2 ? parts[1].substring(0, 2) : parts[1];
    paise = int.parse(f.padRight(2, '0'));
  }
  return whole * 100 + paise;
}

/// The field text for an amount: "18,450" or "18,450.75".
String fieldFromPaise(int paise) {
  final r = groupIndian(paise ~/ 100);
  final p = paise % 100;
  return p == 0 ? r : '$r.${p.toString().padLeft(2, '0')}';
}

/// Big "₹ 0" amount card used by Add money, Correct and Setup.
class AmountCard extends StatelessWidget {
  const AmountCard({
    super.key,
    required this.label,
    required this.controller,
    this.placeholder = '0',
    this.trailing,
    this.onChanged,
    this.autofocus = false,
  });
  final String label;
  final TextEditingController controller;
  final String placeholder;
  final Widget? trailing;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    final big = inter(34, w: FontWeight.w600, c: pz.text, ls: -0.8);
    return PzCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PzLabel(label),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text('₹', style: big),
              const SizedBox(width: 4),
              Expanded(
                child: TextField(
                  // keyboard must not learn payees, names or notes
                  enableIMEPersonalizedLearning: false,
                  enableSuggestions: false,
                  autocorrect: false,
                  controller: controller,
                  autofocus: autofocus,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [IndianAmountFormatter()],
                  style: big,
                  onChanged: onChanged,
                  decoration: InputDecoration(
                    isCollapsed: true,
                    border: InputBorder.none,
                    hintText: placeholder,
                    hintStyle: big.copyWith(
                      color: pz.text.withValues(alpha: 0.3),
                    ),
                    contentPadding: const EdgeInsets.symmetric(vertical: 4),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ],
      ),
    );
  }
}

/// Note field with the pencil, as on Pay and Add money.
class NoteField extends StatelessWidget {
  const NoteField({super.key, required this.controller, this.onChanged});
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return PzCard(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: SizedBox(
        height: 48,
        child: Row(
          children: [
            PzIcon(PzIcons.pencil, size: 18, color: pz.muted, stroke: 1.7),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                // keyboard must not learn payees, names or notes
                enableIMEPersonalizedLearning: false,
                enableSuggestions: false,
                autocorrect: false,
                controller: controller,
                maxLength: 50,
                onChanged: onChanged,
                style: inter(15, c: pz.text),
                decoration: InputDecoration(
                  isCollapsed: true,
                  border: InputBorder.none,
                  counterText: '',
                  hintText: 'Add a note (optional)',
                  hintStyle: inter(15, c: pz.muted),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A month like "November" for the current year, "November 2025" otherwise.
String monthName(int mi, {int? currentMi}) {
  const names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  final n = names[mi % 12];
  final cy = (currentMi ?? mi) ~/ 12;
  return mi ~/ 12 == cy ? n : '$n ${mi ~/ 12}';
}

const _short = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
String shortMonth(int mi) => _short[mi % 12];

String dayLabel(DateTime d, DateTime now) {
  final a = DateTime(d.year, d.month, d.day);
  final b = DateTime(now.year, now.month, now.day);
  final diff = b.difference(a).inDays;
  if (diff == 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  return '${d.day} ${_short[d.month - 1]}${d.year == now.year ? '' : ' ${d.year}'}';
}

String timeLabel(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'AM' : 'PM'}';
}

String ordinal(int n) {
  if (n >= 11 && n <= 13) return '${n}th';
  return switch (n % 10) {
    1 => '${n}st',
    2 => '${n}nd',
    3 => '${n}rd',
    _ => '${n}th',
  };
}

/// Small ₹ field that saves as you type (Invested and Owes me "earlier"
/// amounts).
class PzInlineAmount extends StatefulWidget {
  const PzInlineAmount({
    super.key,
    required this.paise,
    required this.onChanged,
  });
  final int paise;
  final ValueChanged<int?> onChanged;

  @override
  State<PzInlineAmount> createState() => _PzInlineAmountState();
}

class _PzInlineAmountState extends State<PzInlineAmount> {
  late final _c = TextEditingController(
    text: widget.paise > 0 ? fieldFromPaise(widget.paise) : '',
  );

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return TextField(
      // keyboard must not learn payees, names or notes
      enableIMEPersonalizedLearning: false,
      enableSuggestions: false,
      autocorrect: false,
      controller: _c,
      textAlign: TextAlign.right,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [IndianAmountFormatter()],
      style: inter(15, c: pz.text),
      decoration: InputDecoration(
        isDense: true,
        hintText: '0',
        hintStyle: inter(15, c: pz.muted),
        prefixText: '₹ ',
        prefixStyle: inter(15, c: pz.text),
        filled: true,
        fillColor: pz.chipGround,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: BorderSide.none,
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
      ),
      onChanged: (v) => widget.onChanged(paiseFromField(v)),
    );
  }
}
