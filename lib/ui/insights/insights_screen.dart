import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../logic/stats.dart' as st;
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../home/home_screen.dart';
import '../widgets/common.dart';
import '../widgets/icons.dart';

const _incomeTints = [
  Color(0xFF7B1E2C),
  Color(0xFFB0566A),
  Color(0xFFDDB0B8),
  Color(0xFFE6E6E3),
];
const _catTints = [
  Color(0xFF7B1E2C),
  Color(0xFF9A3A4A),
  Color(0xFFB8606E),
  Color(0xFFD08E99),
  Color(0xFFE6BCC3),
  Color(0xFFE6E6E3),
];

/// Insights: plain facts, no verdicts. One month switcher drives Income and
/// Expenses; the other two cards look at six months.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  int? _mi;
  bool _catsOpen = false;
  bool _habOpen = false;
  String? _habit;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final cur = s.monthIndex;
    final first = s.txns.isEmpty
        ? cur
        : s.txns.map((t) => monthIndexOf(t.at)).reduce(math.min);
    final mi = (_mi ?? cur).clamp(first, cur);

    return Column(
      children: [
        PzHeader(
          balance: s.balance,
          onBalanceTap: () => HomeScreen.openCorrect(context),
        ),
        Expanded(
          child: PzRise(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Previous month',
                      onPressed: mi > first
                          ? () => setState(() => _mi = mi - 1)
                          : null,
                      icon: PzIcon(
                        PzIcons.chevronLeft,
                        size: 20,
                        color: mi > first ? pz.text : pz.line,
                      ),
                    ),
                    SizedBox(
                      width: 120,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 250),
                        child: Text(
                          monthName(mi, currentMi: cur),
                          key: ValueKey(mi),
                          textAlign: TextAlign.center,
                          style: inter(
                            15,
                            w: FontWeight.w600,
                            c: pz.text,
                            ls: 0.2,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next month',
                      onPressed: mi < cur
                          ? () => setState(() => _mi = mi + 1)
                          : null,
                      icon: PzIcon(
                        PzIcons.chevronRight,
                        size: 20,
                        color: mi < cur ? pz.text : pz.line,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _income(s, pz, mi),
                const SizedBox(height: 14),
                _expenses(s, pz, mi),
                const SizedBox(height: 14),
                _investVsSpent(s, pz, mi),
                const SizedBox(height: 14),
                _habits(s, pz, mi),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _cardTitle(Pz pz, String a, String b) => Row(
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Expanded(
        child: Text(
          a,
          style: inter(15, w: FontWeight.w600, c: pz.text),
        ),
      ),
      Text(
        b,
        style: inter(
          b.startsWith('₹') ? 15 : 13,
          w: b.startsWith('₹') ? FontWeight.w600 : FontWeight.w400,
          c: b.startsWith('₹') ? pz.text : pz.muted,
        ),
      ),
    ],
  );

  Widget _income(AppState s, Pz pz, int mi) {
    final inc = st.incomeIn(s.txns, mi);
    final exp = st.spentIn(s.txns, mi);
    final inv = st.investedIn(s.txns, mi);
    final lent = st.lentIn(s.txns, mi);
    final unspent = math.max(0, inc - exp - inv - lent);
    final base = math.max(inc, exp + inv + lent);
    final values = [exp, inv, lent, unspent];
    const names = ['Expenses', 'Invested', 'Lent', 'Unspent'];

    // Thin ticks where the previous 3 months' averages would end.
    List<double>? ticks;
    if (base > 0) {
      final a = [
        st.priorAverage(s.txns, mi, st.spentIn),
        st.priorAverage(s.txns, mi, st.investedIn),
        st.priorAverage(s.txns, mi, st.lentIn),
      ];
      if (a.every((x) => x != null)) {
        var acc = 0.0;
        ticks = [for (final x in a) (acc += x!) / base]
            .where((f) => f > 0 && f < 1)
            .toList();
      }
    }

    return PzCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardTitle(pz, 'Income', inr(inc)),
          const SizedBox(height: 12),
          SegBar(
            values: values,
            colors: _incomeTints,
            total: base,
            ticks: ticks,
            tickColor: pz.text,
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < 4; i++)
            if (values[i] > 0 || i < 3)
              SizedBox(
                height: 30,
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _incomeTints[i],
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(names[i], style: inter(14, c: pz.text)),
                    ),
                    Text(
                      inr(values[i]),
                      style: inter(14, w: FontWeight.w600, c: pz.text),
                    ),
                    SizedBox(
                      width: 44,
                      child: Text(
                        base == 0 ? '' : '${(values[i] * 100 / base).round()}%',
                        textAlign: TextAlign.right,
                        style: inter(13, c: pz.muted),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _expenses(AppState s, Pz pz, int mi) {
    final by = st.byCategory(s.txns, mi);
    final total = by.fold(0, (a, e) => a + e.value);
    final cats = s.categories
        .where((c) => c.group == CatGroup.expense)
        .toList();
    final spentIds = by.map((e) => e.key).toSet();
    final zero = cats
        .where((c) => !spentIds.contains(c.id) && !c.hidden)
        .toList();
    final top = by.take(5).toList();
    final other = by.skip(5).fold(0, (a, e) => a + e.value);
    Widget row(String id, int v, Color c, {bool dim = false}) => SizedBox(
      height: 36,
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              s.category(id)?.name ?? 'Miscellaneous',
              style: inter(14, c: dim ? pz.muted : pz.text),
            ),
          ),
          Text(
            inr(v),
            style: inter(14, w: FontWeight.w600, c: dim ? pz.muted : pz.text),
          ),
        ],
      ),
    );
    return PzCard(
      onTap: () => setState(() => _catsOpen = !_catsOpen),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardTitle(pz, 'Expenses', inr(total)),
          const SizedBox(height: 12),
          SegBar(
            values: [...top.map((e) => e.value), other],
            colors: _catTints,
            total: total,
          ),
          const SizedBox(height: 4),
          for (var i = 0; i < top.length; i++)
            row(top[i].key, top[i].value, _catTints[i]),
          AnimatedSize(
            duration: const Duration(milliseconds: 550),
            curve: pzEase,
            alignment: Alignment.topCenter,
            child: _catsOpen
                ? Column(
                    children: [
                      for (final e in by.skip(5))
                        row(e.key, e.value, _catTints[5]),
                      for (final c in zero)
                        row(c.id, 0, _catTints[5], dim: true),
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
          SizedBox(
            height: 24,
            child: Center(
              child: AnimatedRotation(
                turns: _catsOpen ? 0.5 : 0,
                duration: const Duration(milliseconds: 450),
                curve: pzEase,
                child: PzIcon(
                  PzIcons.chevronDown,
                  size: 20,
                  color: pz.muted,
                  stroke: 2,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _investVsSpent(AppState s, Pz pz, int mi) {
    final months = [for (var k = 5; k >= 0; k--) mi - k];
    final pcts = [for (final m in months) st.investVsSpend(s.txns, m)];
    Widget half(String label, int now, List<double> series) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: inter(13, c: pz.muted)),
          const SizedBox(height: 6),
          Text(
            '$now%',
            style: inter(30, w: FontWeight.w600, c: pz.text, h: 34, ls: -0.5),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 36,
            child: CustomPaint(
              size: Size.infinite,
              painter: _Spark(series, pz.accentInk),
            ),
          ),
        ],
      ),
    );
    return PzCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _cardTitle(pz, 'Invested vs spent', '6 months'),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              children: [
                half('Invested', pcts.last.invest, [
                  for (final p in pcts) p.invest.toDouble(),
                ]),
                Container(
                  width: 1,
                  color: pz.line,
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                ),
                half('Spent', pcts.last.spend, [
                  for (final p in pcts) p.spend.toDouble(),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _habits(AppState s, Pz pz, int mi) {
    final cats = s.categories
        .where((c) => c.group == CatGroup.expense && !c.hidden)
        .map((c) => c.id);
    final list = st
        .habits(s.txns, mi, cats)
        .where((h) => h.now > 0 || (h.before ?? 0) > 0)
        .toList();
    final months = [for (var k = 5; k >= 0; k--) mi - k];
    int countIn(int m) => _habit == null
        ? st.inMonth(s.txns, m).where((t) => t.kind == TxKind.expense).length
        : (st.countByCategory(s.txns, m)[_habit] ?? 0);
    final counts = [for (final m in months) countIn(m)];
    final maxC = counts.fold(1, math.max);

    Widget hrow(st.Habit h) {
      final on = _habit == h.categoryId;
      final up = h.change > 0;
      return InkWell(
        onTap: () => setState(() => _habit = on ? null : h.categoryId),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: on ? pz.selFill : Colors.transparent,
            border: Border(top: BorderSide(color: pz.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  s.category(h.categoryId)?.name ?? '',
                  style: inter(14, c: pz.text),
                ),
              ),
              if (h.before != null) ...[
                Text('${h.before}×', style: inter(14, c: pz.muted)),
                const SizedBox(width: 6),
                PzIcon('M5 12h14 M13 6l6 6-6 6', size: 14, color: pz.muted),
                const SizedBox(width: 6),
              ],
              SizedBox(
                width: 32,
                child: Text(
                  '${h.now}×',
                  textAlign: TextAlign.right,
                  style: inter(
                    14,
                    w: FontWeight.w600,
                    c: up ? pz.accentInk : pz.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return PzCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => _habOpen = !_habOpen),
            child: _cardTitle(
              pz,
              'Habits',
              _habit == null
                  ? 'All expenses'
                  : (s.category(_habit)?.name ?? ''),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 132,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < months.length; i++)
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          '${counts[i]}',
                          style: inter(
                            11,
                            w: i == 5 ? FontWeight.w600 : FontWeight.w400,
                            c: i == 5 ? pz.text : pz.muted,
                          ),
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 84,
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 600),
                              curve: pzEase,
                              width: 26,
                              height: math.max(2, 84 * counts[i] / maxC),
                              decoration: BoxDecoration(
                                color: i == 5 ? pz.accent : pz.navLine,
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(3),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          shortMonth(months[i]),
                          style: inter(
                            11,
                            w: i == 5 ? FontWeight.w600 : FontWeight.w400,
                            c: i == 5 ? pz.text : pz.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          for (final h in list.take(3)) hrow(h),
          AnimatedSize(
            duration: const Duration(milliseconds: 550),
            curve: pzEase,
            alignment: Alignment.topCenter,
            child: _habOpen
                ? Column(children: [for (final h in list.skip(3)) hrow(h)])
                : const SizedBox(width: double.infinity),
          ),
          if (list.length > 3)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _habOpen = !_habOpen),
              child: SizedBox(
                height: 24,
                child: Center(
                  child: AnimatedRotation(
                    turns: _habOpen ? 0.5 : 0,
                    duration: const Duration(milliseconds: 450),
                    curve: pzEase,
                    child: PzIcon(
                      PzIcons.chevronDown,
                      size: 20,
                      color: pz.muted,
                      stroke: 2,
                    ),
                  ),
                ),
              ),
            )
          else
            const SizedBox(height: 10),
        ],
      ),
    );
  }
}

/// One horizontal bar split into parts that glide to new widths.
class SegBar extends StatelessWidget {
  const SegBar({
    super.key,
    required this.values,
    required this.colors,
    required this.total,
    this.ticks,
    this.tickColor,
  });
  final List<int> values;
  final List<Color> colors;
  final int total;
  final List<double>? ticks;
  final Color? tickColor;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return SizedBox(
      height: 22,
      child: LayoutBuilder(
        builder: (_, box) {
          final w = box.maxWidth;
          final parts = <Widget>[];
          if (total <= 0) {
            parts.add(Container(width: w, height: 14, color: pz.chipGround));
          } else {
            for (var i = 0; i < values.length; i++) {
              if (values[i] <= 0) continue;
              if (parts.isNotEmpty) parts.add(const SizedBox(width: 2));
              parts.add(
                AnimatedContainer(
                  duration: const Duration(milliseconds: 600),
                  curve: pzEase,
                  width: math.max(0, w * values[i] / total - 2),
                  height: 14,
                  color: colors[math.min(i, colors.length - 1)],
                ),
              );
            }
          }
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: 4,
                left: 0,
                right: 0,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: Row(children: parts),
                ),
              ),
              for (final t in ticks ?? const <double>[])
                Positioned(
                  left: w * t - 1,
                  top: 0,
                  child: Container(
                    width: 2,
                    height: 22,
                    decoration: BoxDecoration(
                      color: tickColor,
                      borderRadius: BorderRadius.circular(1),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Six-month line ending in an arrowhead.
class _Spark extends CustomPainter {
  _Spark(this.v, this.color);
  final List<double> v;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    final lo = v.reduce(math.min), hi = v.reduce(math.max);
    final span = (hi - lo).abs() < 1e-9 ? 1.0 : hi - lo;
    final pts = [
      for (var i = 0; i < v.length; i++)
        Offset(
          (size.width - 8) * i / (v.length - 1),
          size.height - 4 - (size.height - 8) * (v[i] - lo) / span,
        ),
    ];
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final q in pts.skip(1)) {
      path.lineTo(q.dx, q.dy);
    }
    canvas.drawPath(path, p);
    final a = pts[pts.length - 2], b = pts.last;
    final ang = math.atan2(b.dy - a.dy, b.dx - a.dx);
    const l = 7.0;
    final head = Path()
      ..moveTo(b.dx - l * math.cos(ang - 0.5), b.dy - l * math.sin(ang - 0.5))
      ..lineTo(b.dx, b.dy)
      ..lineTo(b.dx - l * math.cos(ang + 0.5), b.dy - l * math.sin(ang + 0.5));
    canvas.drawPath(head, p);
  }

  @override
  bool shouldRepaint(_Spark o) => o.v != v || o.color != color;
}
