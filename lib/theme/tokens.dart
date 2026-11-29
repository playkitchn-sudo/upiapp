import 'package:material_ui/material_ui.dart';

/// Pause design tokens (canvas "E · Clean bank", Nov 29).
@immutable
class Pz extends ThemeExtension<Pz> {
  const Pz({
    required this.ground,
    required this.card,
    required this.line,
    required this.text,
    required this.muted,
    required this.header,
    required this.accent,
    required this.accentInk,
    required this.selFill,
    required this.selLine,
    required this.chipGround,
    required this.gold,
    required this.goldText,
    required this.navBg,
    required this.navLine,
    required this.rowOpen,
  });

  final Color ground, card, line, text, muted;
  final Color header, accent, accentInk, selFill, selLine, chipGround;
  final Color gold, goldText, navBg, navLine, rowOpen;

  static const light = Pz(
    ground: Color(0xFFF3F3F1),
    card: Color(0xFFFFFFFF),
    line: Color(0xFFF0F0EE),
    text: Color(0xFF1A1A1A),
    muted: Color(0xFF5C5C5C),
    header: Color(0xFF7B1E2C),
    accent: Color(0xFF7B1E2C),
    accentInk: Color(0xFF7B1E2C),
    selFill: Color(0xFFF7ECEE),
    selLine: Color(0xFF7B1E2C),
    chipGround: Color(0xFFF3F3F1),
    gold: Color(0xFFC8A15A),
    goldText: Color(0xFFE7C98A),
    navBg: Color(0xFFFFFFFF),
    navLine: Color(0xFFE6E6E3),
    rowOpen: Color(0xFFFAF4F5),
  );

  static const dark = Pz(
    ground: Color(0xFF121012),
    card: Color(0xFF1D1A1C),
    line: Color(0xFF302A2D),
    text: Color(0xFFF2ECE8),
    muted: Color(0xFFA89EA0),
    header: Color(0xFF4A1220),
    accent: Color(0xFF9B2C3C),
    accentInk: Color(0xFFD97A88),
    selFill: Color(0xFF3A1A22),
    selLine: Color(0xFFD97A88),
    chipGround: Color(0xFF262124),
    gold: Color(0xFFC8A15A),
    goldText: Color(0xFFE7C98A),
    navBg: Color(0xFF1D1A1C),
    navLine: Color(0xFF302A2D),
    rowOpen: Color(0xFF241D20),
  );

  static Pz of(BuildContext context) => Theme.of(context).extension<Pz>()!;

  @override
  Pz copyWith() => this;

  @override
  Pz lerp(Pz? other, double t) => t < 0.5 ? this : (other ?? this);
}

/// Slow-fast-slow, as used across the prototype.
const Curve pzEase = Cubic(0.65, 0, 0.35, 1);
const Curve pzOut = Cubic(0.2, 0.8, 0.25, 1);
const Curve pzSpring = Cubic(0.25, 0.9, 0.3, 1.15);

/// Text in Inter or Fraunces with the variable weight applied.
TextStyle inter(
  double size, {
  FontWeight w = FontWeight.w400,
  Color? c,
  double? h,
  double? ls,
}) => TextStyle(
  fontFamily: 'Inter',
  fontSize: size,
  fontWeight: w,
  fontVariations: [FontVariation('wght', w.value.toDouble())],
  color: c,
  height: h == null ? null : h / size,
  letterSpacing: ls,
  fontFeatures: const [FontFeature.tabularFigures()],
);

TextStyle fraunces(double size, {FontWeight w = FontWeight.w600, Color? c}) =>
    TextStyle(
      fontFamily: 'Fraunces',
      fontSize: size,
      fontWeight: w,
      fontVariations: [FontVariation('wght', w.value.toDouble())],
      color: c,
    );

ThemeData pzTheme(Brightness b) {
  final pz = b == Brightness.dark ? Pz.dark : Pz.light;
  return ThemeData(
    brightness: b,
    fontFamily: 'Inter',
    scaffoldBackgroundColor: pz.ground,
    colorScheme: ColorScheme.fromSeed(
      seedColor: const Color(0xFF7B1E2C),
      brightness: b,
      primary: pz.accent,
      surface: pz.card,
    ),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    textSelectionTheme: TextSelectionThemeData(cursorColor: pz.accentInk),
    extensions: [pz],
  );
}

/// Indian grouping: 184502 → "1,84,502".
String groupIndian(int rupees) {
  final neg = rupees < 0;
  var s = rupees.abs().toString();
  if (s.length > 3) {
    final last3 = s.substring(s.length - 3);
    var rest = s.substring(0, s.length - 3);
    final parts = <String>[];
    while (rest.length > 2) {
      parts.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) parts.insert(0, rest);
    s = '${parts.join(',')},$last3';
  }
  return neg ? '-$s' : s;
}

/// "₹18,450" or "₹18,450.50" from paise. Sign is dropped; callers add it.
String inr(int paise) {
  final p = paise.abs();
  final r = p ~/ 100;
  final f = p % 100;
  return '₹${groupIndian(r)}${f == 0 ? '' : '.${f.toString().padLeft(2, '0')}'}';
}
