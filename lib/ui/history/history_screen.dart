import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../logic/stats.dart' as st;
import '../../state/app_state.dart';
import '../../theme/tokens.dart';
import '../home/home_screen.dart';
import '../pay/edit_payment_screen.dart';
import '../pay/pay_screen.dart';
import '../widgets/common.dart';
import '../widgets/icons.dart';

/// What a transaction row says under the name.
String txnLabel(AppState s, Txn t) => switch (t.kind) {
  TxKind.expense => s.category(t.categoryId ?? 'misc')?.name ?? 'Miscellaneous',
  TxKind.investment => 'Investment · ${s.category(t.sub)?.name ?? ''}',
  TxKind.lent => 'Lent · ${s.person(t.personId)?.name ?? ''}',
  TxKind.moneyIn => 'Money in',
  TxKind.repayment => 'Repayment',
  TxKind.borrowed => 'Borrowed · ${s.person(t.personId)?.name ?? ''}',
  TxKind.repaid => 'Repaid · ${s.person(t.personId)?.name ?? ''}',
  TxKind.adjustIn || TxKind.adjustOut => 'Balance corrected',
  TxKind.withdrawn => 'Cash',
};

String txnTitle(AppState s, Txn t) {
  if (t.kind == TxKind.adjustIn || t.kind == TxKind.adjustOut) {
    return 'Balance corrected ${t.kind == TxKind.adjustIn ? '+' : '−'}${inr(t.amountPaise)}';
  }
  if (t.kind == TxKind.withdrawn) return 'Cash withdrawn';
  if (t.kind == TxKind.repayment)
    return s.person(t.personId)?.name ?? 'Repayment';
  if (t.kind == TxKind.moneyIn && t.payeeName == null) {
    return switch (t.inSource) {
      InSource.salary => 'Salary',
      InSource.cash => 'Cash',
      _ => t.source == TxSource.correction ? 'Balance corrected' : 'Received',
    };
  }
  return t.payeeName ?? t.payeeVpa ?? 'Payment';
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final _q = TextEditingController();
  bool _freqOpen = false;
  String? _open;

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  bool _hit(AppState s, Txn t, String q) {
    if (q.isEmpty) return true;
    final rupees = (t.amountPaise ~/ 100).toString();
    return [
      txnTitle(s, t),
      txnLabel(s, t),
      t.payeeVpa ?? '',
      rupees,
      t.note ?? '',
    ].any((x) => x.toLowerCase().contains(q));
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final pz = Pz.of(context);
    final q = _q.text.trim().toLowerCase();
    final list = s.txns.where((t) => _hit(s, t, q)).toList();

    // Group by day, newest first.
    final groups = <String, List<Txn>>{};
    for (final t in list) {
      groups.putIfAbsent(dayLabel(t.at, s.now), () => []).add(t);
    }

    final freq = st.frequentPayees(s.txns).take(8).toList();

    return Column(
      children: [
        PzHeader(
          balance: s.balance,
          onBalanceTap: () => HomeScreen.openCorrect(context),
        ),
        Expanded(
          child: PzRise(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                _search(pz),
                if (q.isEmpty && freq.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _frequent(s, pz, freq),
                ],
                for (final e in groups.entries) ...[
                  const SizedBox(height: 14),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 4, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            e.key,
                            style: inter(13, w: FontWeight.w600, c: pz.muted),
                          ),
                        ),
                        Text(
                          inr(
                            e.value
                                .where(
                                  (t) =>
                                      t.ok &&
                                      t.kind.isOut &&
                                      t.kind != TxKind.adjustOut,
                                )
                                .fold(0, (a, t) => a + t.amountPaise),
                          ),
                          style: inter(13, c: pz.muted),
                        ),
                      ],
                    ),
                  ),
                  PzCard(
                    child: Column(
                      children: [
                        for (var i = 0; i < e.value.length; i++)
                          _row(s, pz, e.value[i], first: i == 0),
                      ],
                    ),
                  ),
                ],
                if (q.isNotEmpty && list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Center(
                      child: Text('No payments', style: inter(14, c: pz.muted)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _search(Pz pz) => PzCard(
    padding: const EdgeInsets.fromLTRB(14, 0, 6, 0),
    child: SizedBox(
      height: 46,
      child: Row(
        children: [
          PzIcon(PzIcons.search, size: 18, color: pz.muted),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              // keyboard must not learn payees, names or notes
              enableIMEPersonalizedLearning: false,
              enableSuggestions: false,
              autocorrect: false,
              controller: _q,
              onChanged: (_) => setState(() {}),
              style: inter(15, c: pz.text),
              decoration: InputDecoration(
                isCollapsed: true,
                border: InputBorder.none,
                hintText: 'Search',
                hintStyle: inter(15, c: pz.muted),
              ),
            ),
          ),
          if (_q.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear search',
              onPressed: () => setState(_q.clear),
              icon: PzIcon(PzIcons.close, size: 16, color: pz.muted, stroke: 2),
            ),
        ],
      ),
    ),
  );

  Widget _frequent(AppState s, Pz pz, List<MapEntry<String, int>> freq) {
    Widget person(MapEntry<String, int> f) {
      final name = s.payees[f.key]?.name ?? f.key;
      return Expanded(
        child: Pressable(
          onTap: () => Navigator.push(
            context,
            pzRoute(
              PayScreen(
                args: PayArgs(
                  source: PaySource.payAgain,
                  vpa: f.key,
                  name: name,
                ),
              ),
            ),
          ),
          // Each name stays inside its own column, with a gap to the next;
          // a single long word ends in "…" instead of breaking mid-word.
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 4, 6, 4),
            child: Column(
              children: [
                PzAvatar(name, size: 46, ring: true),
                const SizedBox(height: 6),
                Text(
                  name,
                  maxLines: name.trim().contains(' ') ? 2 : 1,
                  softWrap: name.trim().contains(' '),
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: inter(12, w: FontWeight.w500, c: pz.text, h: 14),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget rowOf(List<MapEntry<String, int>> items) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < 4; i++)
          i < items.length
              ? person(items[i])
              : const Expanded(child: SizedBox()),
      ],
    );

    return PzCard(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              'Frequent',
              style: inter(15, w: FontWeight.w600, c: pz.text),
            ),
          ),
          const SizedBox(height: 8),
          rowOf(freq.take(4).toList()),
          AnimatedSize(
            duration: const Duration(milliseconds: 550),
            curve: pzEase,
            child: _freqOpen && freq.length > 4
                ? Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: rowOf(freq.skip(4).toList()),
                  )
                : const SizedBox(width: double.infinity),
          ),
          if (freq.length > 4)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => setState(() => _freqOpen = !_freqOpen),
              child: SizedBox(
                height: 26,
                width: double.infinity,
                child: Center(
                  child: AnimatedRotation(
                    turns: _freqOpen ? 0.5 : 0,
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

  Widget _row(AppState s, Pz pz, Txn t, {required bool first}) {
    final open = _open == t.id;
    final title = txnTitle(s, t);
    final failed = t.status == TxStatus.failed;
    final isIn = !t.kind.isOut;
    final canEdit =
        t.ok &&
        (t.kind == TxKind.expense ||
            t.kind == TxKind.investment ||
            t.kind == TxKind.lent ||
            t.kind == TxKind.repaid);
    Widget detail(String k, Widget v) => SizedBox(
      height: 26,
      child: Row(
        children: [
          Text(k, style: inter(13, c: pz.muted)),
          const Spacer(),
          v,
        ],
      ),
    );
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        color: open ? pz.rowOpen : Colors.transparent,
        border: first ? null : Border(top: BorderSide(color: pz.line)),
      ),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _open = open ? null : t.id),
            child: SizedBox(
              height: 64,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    PzAvatar(title, size: 38),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: inter(15, w: FontWeight.w600, c: pz.text),
                          ),
                          Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(text: txnLabel(s, t)),
                                if (failed)
                                  TextSpan(
                                    text: ' · Failed',
                                    style: inter(
                                      12,
                                      w: FontWeight.w600,
                                      c: pz.accentInk,
                                    ),
                                  ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: inter(12, c: pz.muted),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      '${isIn ? '+' : ''}${inr(t.amountPaise)}',
                      style:
                          inter(
                            15,
                            w: FontWeight.w600,
                            c: failed ? pz.muted : pz.text,
                          ).copyWith(
                            decoration: failed
                                ? TextDecoration.lineThrough
                                : null,
                          ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 500),
            curve: pzEase,
            alignment: Alignment.topCenter,
            child: !open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(66, 0, 16, 12),
                    child: Column(
                      children: [
                        if (t.payeeVpa != null)
                          detail(
                            'UPI ID',
                            Text(t.payeeVpa!, style: inter(13, c: pz.text)),
                          ),
                        detail(
                          'Time',
                          Text(timeLabel(t.at), style: inter(13, c: pz.text)),
                        ),
                        if (t.upiRef != null || t.upiTxnId != null)
                          detail(
                            'Ref',
                            Text(
                              t.upiRef ?? t.upiTxnId!,
                              style: inter(13, c: pz.text),
                            ),
                          ),
                        if (t.note != null)
                          detail(
                            'Note',
                            Text(t.note!, style: inter(13, c: pz.text)),
                          ),
                        if (canEdit)
                          detail(
                            'Category',
                            Pressable(
                              onTap: () => Navigator.push(
                                context,
                                pzRoute(EditPaymentScreen(txn: t)),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 4,
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      txnLabel(s, t),
                                      style: inter(
                                        13,
                                        w: FontWeight.w600,
                                        c: pz.accentInk,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    PzIcon(
                                      PzIcons.pencil,
                                      size: 15,
                                      color: pz.accentInk,
                                      stroke: 2,
                                    ),
                                  ],
                                ),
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
}
