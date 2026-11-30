import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../logic/stats.dart' as st;
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../home/home_screen.dart';
import '../widgets/common.dart';
import '../widgets/icons.dart';

/// Invested: all-time holdings per type (with what was held before Pause),
/// then the month switcher, total, split by kind, payments by day.
class InvestedScreen extends StatefulWidget {
  const InvestedScreen({super.key});

  @override
  State<InvestedScreen> createState() => _InvestedScreenState();
}

class _InvestedScreenState extends State<InvestedScreen> {
  int? _mi;
  bool _edit = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final cur = s.monthIndex;
    final first = s.txns.isEmpty
        ? cur
        : s.txns.map((t) => monthIndexOf(t.at)).reduce(math.min);
    final mi = (_mi ?? cur).clamp(first, cur);
    final list = st
        .inMonth(s.txns, mi)
        .where((t) => t.kind == TxKind.investment)
        .toList();
    final total = st.sumOf(list);
    final byKind = <String, int>{};
    for (final t in list) {
      byKind[t.sub ?? ''] = (byKind[t.sub ?? ''] ?? 0) + t.amountPaise;
    }
    final kinds = s.categories
        .where((c) => c.group == CatGroup.investment && (byKind[c.id] ?? 0) > 0)
        .toList();
    final days = <String, List<Txn>>{};
    for (final t in list) {
      days.putIfAbsent(dayLabel(t.at, s.now), () => []).add(t);
    }

    return Scaffold(
      backgroundColor: pz.ground,
      body: Column(
        children: [
          PzHeader(
            balance: s.balance,
            leading: const PzBackRow(),
            onBalanceTap: () => HomeScreen.openCorrect(context),
          ),
          Expanded(
            child: PzRise(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  _holdings(s, pz),
                  const SizedBox(height: 8),
                  Center(
                    child: TextButton(
                      onPressed: () => setState(() => _edit = !_edit),
                      child: Text(
                        _edit ? 'Done' : 'Add / Edit',
                        style: inter(15, w: FontWeight.w600, c: pz.accentInk),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  MonthSwitcher(
                    mi: mi,
                    first: first,
                    current: cur,
                    onChanged: (m) => setState(() => _mi = m),
                  ),
                  const SizedBox(height: 8),
                  PzCard(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Invested',
                          style: inter(15, w: FontWeight.w600, c: pz.text),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          inr(total),
                          style: inter(
                            32,
                            w: FontWeight.w600,
                            c: pz.text,
                            h: 38,
                            ls: -0.5,
                          ),
                        ),
                        if (kinds.isNotEmpty) const SizedBox(height: 10),
                        for (final k in kinds)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        k.name,
                                        style: inter(14, c: pz.text),
                                      ),
                                    ),
                                    Text(
                                      inr(byKind[k.id]!),
                                      style: inter(
                                        14,
                                        w: FontWeight.w600,
                                        c: pz.text,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                LayoutBuilder(
                                  builder: (_, b) => Align(
                                    alignment: Alignment.centerLeft,
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 600,
                                      ),
                                      curve: pzEase,
                                      height: 4,
                                      width: b.maxWidth * byKind[k.id]! / total,
                                      color: pz.accent,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  for (final e in days.entries) ...[
                    const SizedBox(height: 14),
                    PzLabel(
                      e.key,
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                    ),
                    PzCard(
                      child: Column(
                        children: [
                          for (var i = 0; i < e.value.length; i++)
                            Container(
                              height: 64,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              decoration: BoxDecoration(
                                border: i == 0
                                    ? null
                                    : Border(top: BorderSide(color: pz.line)),
                              ),
                              child: Row(
                                children: [
                                  PzAvatar(
                                    e.value[i].payeeName ?? '?',
                                    size: 38,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          e.value[i].payeeName ??
                                              e.value[i].payeeVpa ??
                                              '',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: inter(
                                            15,
                                            w: FontWeight.w600,
                                            c: pz.text,
                                          ),
                                        ),
                                        Text(
                                          s.category(e.value[i].sub)?.name ??
                                              '',
                                          style: inter(12, c: pz.muted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    inr(e.value[i].amountPaise),
                                    style: inter(
                                      15,
                                      w: FontWeight.w600,
                                      c: pz.text,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

extension on _InvestedScreenState {
  /// All-time total per investment type. In edit mode every type shows a
  /// field for what was already invested before Pause; it saves as typed.
  Widget _holdings(AppState s, Pz pz) {
    final h = s.holdings;
    final total = h.values.fold(0, (a, b) => a + b);
    final types = s.categories
        .where(
          (c) =>
              c.group == CatGroup.investment &&
              (_edit ? !c.hidden : (h[c.id] ?? 0) > 0),
        )
        .toList();
    return PzCard(
      key: const ValueKey('holdings'),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'All time',
            style: inter(15, w: FontWeight.w600, c: pz.text),
          ),
          const SizedBox(height: 6),
          Text(
            inr(total),
            style: inter(32, w: FontWeight.w600, c: pz.text, h: 38, ls: -0.5),
          ),
          if (types.isNotEmpty) const SizedBox(height: 8),
          for (final c in types)
            SizedBox(
              height: _edit ? 52 : 34,
              child: Row(
                children: [
                  PzIcon(
                    PzIcons.byKey[c.icon] ?? PzIcons.custom,
                    size: 18,
                    color: pz.muted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(c.name, style: inter(14, c: pz.text)),
                  ),
                  if (_edit)
                    SizedBox(
                      width: 140,
                      child: _HoldingField(
                        key: ValueKey('holding-${c.id}'),
                        paise: s.holdingBefore(c.id),
                        onChanged: (p) => s.setHoldingBefore(c.id, p),
                      ),
                    )
                  else
                    Text(
                      inr(h[c.id]!),
                      style: inter(14, w: FontWeight.w600, c: pz.text),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _HoldingField extends StatefulWidget {
  const _HoldingField({
    super.key,
    required this.paise,
    required this.onChanged,
  });
  final int paise;
  final ValueChanged<int?> onChanged;

  @override
  State<_HoldingField> createState() => _HoldingFieldState();
}

class _HoldingFieldState extends State<_HoldingField> {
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

class MonthSwitcher extends StatelessWidget {
  const MonthSwitcher({
    super.key,
    required this.mi,
    required this.first,
    required this.current,
    required this.onChanged,
  });
  final int mi, first, current;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: 'Previous month',
          onPressed: mi > first ? () => onChanged(mi - 1) : null,
          icon: PzIcon(
            PzIcons.chevronLeft,
            size: 20,
            color: mi > first ? pz.text : pz.line,
          ),
        ),
        SizedBox(
          width: 120,
          child: Text(
            monthName(mi, currentMi: current),
            textAlign: TextAlign.center,
            style: inter(15, w: FontWeight.w600, c: pz.text, ls: 0.2),
          ),
        ),
        IconButton(
          tooltip: 'Next month',
          onPressed: mi < current ? () => onChanged(mi + 1) : null,
          icon: PzIcon(
            PzIcons.chevronRight,
            size: 20,
            color: mi < current ? pz.text : pz.line,
          ),
        ),
      ],
    );
  }
}
