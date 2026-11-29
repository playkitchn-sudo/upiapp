import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../home/home_screen.dart';
import '../pay/pay_screen.dart';
import '../widgets/common.dart';
import '../widgets/icons.dart';

String monthsLabel(int? m) =>
    m == null ? 'No end' : '$m ${m == 1 ? 'month' : 'months'}';

/// Fixed this month: paid rows tick, unpaid rows open Pay pre-filled.
/// Add / Edit turns the list into inline forms.
class FixedScreen extends StatefulWidget {
  const FixedScreen({super.key});

  @override
  State<FixedScreen> createState() => _FixedScreenState();
}

class _FixedScreenState extends State<FixedScreen> {
  bool _edit = false;
  String? _open;
  final _new = FixedDraft();
  bool _adding = false;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final mi = s.monthIndex;
    final items = s.fixedThisMonth();
    final total = items.fold(0, (a, f) => a + f.item.amountPaise);
    final paid = items.where((f) => f.paid != null).length;

    String sub(FixedItem f, Txn? paidTx) {
      final left = f.leftAt(mi);
      final leftText = left == null ? '' : ' · ${left - 1} left';
      if (paidTx != null)
        return 'Paid ${paidTx.at.day} ${shortMonth(monthIndexOf(paidTx.at))}$leftText';
      final day = math.min(f.day, daysInMonth(mi));
      return 'Due $day ${shortMonth(mi)}';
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
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                children: [
                  PzCard(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                monthName(mi),
                                style: inter(
                                  15,
                                  w: FontWeight.w600,
                                  c: pz.text,
                                ),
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
                            ],
                          ),
                        ),
                        if (items.isNotEmpty)
                          Text(
                            '$paid of ${items.length} paid',
                            style: inter(14, w: FontWeight.w600, c: pz.muted),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  PzCard(
                    child: Column(
                      children: [
                        if (!_edit)
                          for (var i = 0; i < items.length; i++)
                            _viewRow(
                              pz,
                              items[i].item,
                              items[i].paid,
                              sub(items[i].item, items[i].paid),
                              i == 0,
                            ),
                        if (_edit) ...[
                          for (var i = 0; i < s.fixed.length; i++)
                            _editRow(s, pz, s.fixed[i], i == 0),
                          _addRow(s, pz),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: TextButton(
                      onPressed: () => setState(() {
                        _edit = !_edit;
                        _open = null;
                        _adding = false;
                      }),
                      child: Text(
                        _edit ? 'Done' : 'Add / Edit',
                        style: inter(15, w: FontWeight.w600, c: pz.accentInk),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _viewRow(Pz pz, FixedItem f, Txn? paid, String sub, bool first) {
    final row = Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        border: first ? null : Border(top: BorderSide(color: pz.line)),
      ),
      child: Row(
        children: [
          paid != null
              ? Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: pz.accent,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const PzIcon(
                    PzIcons.check,
                    size: 16,
                    color: Colors.white,
                    stroke: 2.2,
                  ),
                )
              : SizedBox(
                  width: 28,
                  height: 28,
                  child: CustomPaint(painter: _DashedRing(pz.muted)),
                ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  f.name,
                  style: inter(15, w: FontWeight.w600, c: pz.text),
                ),
                Text(sub, style: inter(12, c: pz.muted)),
              ],
            ),
          ),
          Text(
            inr(f.amountPaise),
            style: inter(15, w: FontWeight.w600, c: pz.text),
          ),
        ],
      ),
    );
    if (paid != null) return row;
    return InkWell(
      onTap: () => Navigator.push(
        context,
        pzRoute(
          PayScreen(
            args: PayArgs(
              source: f.payeeVpa == null ? PaySource.upiId : PaySource.fixed,
              vpa: f.payeeVpa,
              name: f.name,
              amountPaise: f.amountPaise,
              fixedId: f.id,
            ),
          ),
        ),
      ),
      child: row,
    );
  }

  Widget _editRow(AppState s, Pz pz, FixedItem f, bool first) {
    final open = _open == f.id;
    final left = f.leftAt(s.monthIndex);
    return Container(
      decoration: BoxDecoration(
        color: open ? pz.rowOpen : Colors.transparent,
        border: first ? null : Border(top: BorderSide(color: pz.line)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 60,
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _open = open ? null : f.id),
                    child: Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  f.name,
                                  style: inter(
                                    15,
                                    w: FontWeight.w600,
                                    c: pz.text,
                                  ),
                                ),
                                Text(
                                  '${ordinal(f.day)}${left == null ? '' : ' · $left left'}',
                                  style: inter(12, c: pz.muted),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            inr(f.amountPaise),
                            style: inter(15, w: FontWeight.w600, c: pz.text),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove',
                  onPressed: () => s.deleteFixed(f),
                  icon: PzIcon(
                    PzIcons.close,
                    size: 16,
                    color: pz.muted,
                    stroke: 2,
                  ),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 500),
            curve: pzEase,
            alignment: Alignment.topCenter,
            child: open
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: FixedForm(
                      draft: FixedDraft.of(f, s.monthIndex),
                      onChanged: (d) {
                        if (!d.valid) return;
                        f
                          ..name = d.name.trim()
                          ..amountPaise = d.amountPaise!
                          ..day = d.day!;
                        if (d.months != f.leftAt(s.monthIndex)) {
                          f
                            ..startMonth = s.monthIndex
                            ..months = d.months;
                        }
                        s.putFixed(f);
                      },
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _addRow(AppState s, Pz pz) {
    return Container(
      decoration: BoxDecoration(
        border: s.fixed.isEmpty
            ? null
            : Border(top: BorderSide(color: pz.line)),
      ),
      child: Column(
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 500),
            curve: pzEase,
            alignment: Alignment.topCenter,
            child: _adding
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    child: FixedForm(
                      draft: _new,
                      onChanged: (_) => setState(() {}),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          TextButton.icon(
            onPressed: !_adding
                ? () => setState(() => _adding = true)
                : _new.valid
                ? () async {
                    await s.putFixed(_new.build(s.monthIndex));
                    setState(() {
                      _adding = false;
                      _new.clear();
                    });
                  }
                : null,
            icon: PzIcon(
              PzIcons.add,
              size: 18,
              color: _adding && !_new.valid ? pz.line : pz.accentInk,
            ),
            label: Text(
              'Add',
              style: inter(
                15,
                w: FontWeight.w600,
                c: _adding && !_new.valid ? pz.muted : pz.accentInk,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Editable values for a fixed item's inline form.
class FixedDraft {
  FixedDraft({this.name = '', this.amountPaise, this.day, this.months});
  factory FixedDraft.of(FixedItem f, int mi) => FixedDraft(
    name: f.name,
    amountPaise: f.amountPaise,
    day: f.day,
    months: f.leftAt(mi),
  );

  String name;
  int? amountPaise;
  int? day;
  int? months;

  bool get valid =>
      name.trim().isNotEmpty &&
      (amountPaise ?? 0) > 0 &&
      day != null &&
      day! >= 1 &&
      day! <= 31;

  FixedItem build(int mi) => FixedItem(
    id: newId(),
    name: name.trim(),
    amountPaise: amountPaise!,
    day: day!,
    startMonth: mi,
    months: months,
  );

  void clear() {
    name = '';
    amountPaise = null;
    day = null;
    months = null;
  }
}

/// Name, ₹ amount, due day (shown as "5th") and a − / + months stepper that
/// starts at "No end".
class FixedForm extends StatefulWidget {
  const FixedForm({super.key, required this.draft, required this.onChanged});
  final FixedDraft draft;
  final ValueChanged<FixedDraft> onChanged;

  @override
  State<FixedForm> createState() => _FixedFormState();
}

class _FixedFormState extends State<FixedForm> {
  late final _name = TextEditingController(text: widget.draft.name);
  late final _amount = TextEditingController(
    text: widget.draft.amountPaise == null
        ? ''
        : fieldFromPaise(widget.draft.amountPaise!),
  );
  late final _day = TextEditingController(
    text: widget.draft.day?.toString() ?? '',
  );

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    _day.dispose();
    super.dispose();
  }

  void _emit() => widget.onChanged(widget.draft);

  @override
  Widget build(BuildContext context) {
    final pz = Pz.of(context);
    final d = widget.draft;
    InputDecoration deco(String hint) => InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: inter(15, c: pz.muted),
      filled: true,
      fillColor: pz.chipGround,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(4),
        borderSide: BorderSide.none,
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    );
    return Column(
      children: [
        TextField(
          // keyboard must not learn payees, names or notes
          enableIMEPersonalizedLearning: false,
          enableSuggestions: false,
          autocorrect: false,
          controller: _name,
          textCapitalization: TextCapitalization.words,
          style: inter(15, c: pz.text),
          decoration: deco('Name'),
          onChanged: (v) {
            d.name = v;
            _emit();
          },
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: TextField(
                // keyboard must not learn payees, names or notes
                enableIMEPersonalizedLearning: false,
                enableSuggestions: false,
                autocorrect: false,
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [IndianAmountFormatter()],
                style: inter(15, c: pz.text),
                decoration: deco('Amount').copyWith(
                  prefixText: '₹ ',
                  prefixStyle: inter(15, c: pz.text),
                ),
                onChanged: (v) {
                  d.amountPaise = paiseFromField(v);
                  _emit();
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextField(
                // keyboard must not learn payees, names or notes
                enableIMEPersonalizedLearning: false,
                enableSuggestions: false,
                autocorrect: false,
                controller: _day,
                keyboardType: TextInputType.number,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(2),
                ],
                style: inter(15, c: pz.text),
                decoration: deco('Day').copyWith(
                  suffixText: d.day == null
                      ? null
                      : ordinal(d.day!).replaceAll(RegExp(r'^\d+'), ''),
                  suffixStyle: inter(15, c: pz.muted),
                ),
                onChanged: (v) {
                  final n = int.tryParse(v);
                  setState(
                    () => d.day = n == null || n < 1 || n > 31 ? null : n,
                  );
                  _emit();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Fewer months',
              onPressed: d.months == null
                  ? null
                  : () {
                      setState(
                        () => d.months = d.months! <= 1 ? null : d.months! - 1,
                      );
                      _emit();
                    },
              icon: PzIcon(
                PzIcons.minus,
                size: 18,
                color: d.months == null ? pz.line : pz.text,
                stroke: 2,
              ),
            ),
            SizedBox(
              width: 110,
              child: Text(
                monthsLabel(d.months),
                textAlign: TextAlign.center,
                style: inter(15, w: FontWeight.w600, c: pz.text),
              ),
            ),
            IconButton(
              tooltip: 'More months',
              onPressed: () {
                setState(() => d.months = (d.months ?? 0) + 1);
                _emit();
              },
              icon: PzIcon(PzIcons.add, size: 18, color: pz.text, stroke: 2),
            ),
          ],
        ),
      ],
    );
  }
}

class _DashedRing extends CustomPainter {
  _DashedRing(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final r = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: size.width / 2 - 1,
    );
    const n = 12;
    for (var i = 0; i < n; i++) {
      canvas.drawArc(r, i * 2 * math.pi / n, math.pi / n, false, p);
    }
  }

  @override
  bool shouldRepaint(_DashedRing o) => o.color != color;
}
