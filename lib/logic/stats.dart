/// Plain calculations over transactions. No UI, no storage: easy to test.
library;

import '../data/models.dart';

Iterable<Txn> inMonth(Iterable<Txn> txns, int mi) =>
    txns.where((t) => t.ok && monthIndexOf(t.at) == mi);

int sumOf(Iterable<Txn> txns) => txns.fold(0, (a, t) => a + t.amountPaise);

/// Expense spending in a month. Fixed costs count once paid, like any other.
int spentIn(Iterable<Txn> txns, int mi) =>
    sumOf(inMonth(txns, mi).where((t) => t.kind == TxKind.expense));

int investedIn(Iterable<Txn> txns, int mi) =>
    sumOf(inMonth(txns, mi).where((t) => t.kind == TxKind.investment));

int lentIn(Iterable<Txn> txns, int mi) =>
    sumOf(inMonth(txns, mi).where((t) => t.kind == TxKind.lent));

/// Money in that counts as income: salary, received, cash. Repayments and
/// balance fixes are not income.
int incomeIn(Iterable<Txn> txns, int mi) =>
    sumOf(inMonth(txns, mi).where((t) => t.kind == TxKind.moneyIn));

/// Per-person amount still owed: lent minus repaid. People at zero drop off.
/// [earlier]: amounts owed from before Pause (old loans, unpaid work).
Map<String, int> owedByPerson(
  Iterable<Txn> txns, [
  Map<String, int> earlier = const {},
]) {
  final m = <String, int>{...earlier};
  for (final t in txns.where((t) => t.ok && t.personId != null)) {
    if (t.kind == TxKind.lent)
      m[t.personId!] = (m[t.personId!] ?? 0) + t.amountPaise;
    if (t.kind == TxKind.repayment)
      m[t.personId!] = (m[t.personId!] ?? 0) - t.amountPaise;
  }
  m.removeWhere((_, v) => v <= 0);
  return m;
}

/// What I owe each person: borrowed minus repaid, plus [earlier] debts.
Map<String, int> owingByPerson(
  Iterable<Txn> txns, [
  Map<String, int> earlier = const {},
]) {
  final m = <String, int>{...earlier};
  for (final t in txns.where((t) => t.ok && t.personId != null)) {
    if (t.kind == TxKind.borrowed)
      m[t.personId!] = (m[t.personId!] ?? 0) + t.amountPaise;
    if (t.kind == TxKind.repaid)
      m[t.personId!] = (m[t.personId!] ?? 0) - t.amountPaise;
  }
  m.removeWhere((_, v) => v <= 0);
  return m;
}

/// Spending per expense category in a month, highest first.
List<MapEntry<String, int>> byCategory(Iterable<Txn> txns, int mi) {
  final m = <String, int>{};
  for (final t in inMonth(txns, mi).where((t) => t.kind == TxKind.expense)) {
    final c = t.categoryId ?? 'misc';
    m[c] = (m[c] ?? 0) + t.amountPaise;
  }
  return m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
}

/// Number of payments per expense category in a month.
Map<String, int> countByCategory(Iterable<Txn> txns, int mi) {
  final m = <String, int>{};
  for (final t in inMonth(txns, mi).where((t) => t.kind == TxKind.expense)) {
    final c = t.categoryId ?? 'misc';
    m[c] = (m[c] ?? 0) + 1;
  }
  return m;
}

/// Average of [f] over the [n] months before [mi] that have any data.
/// Null when there is no earlier month to compare with.
double? priorAverage(
  Iterable<Txn> txns,
  int mi,
  int Function(Iterable<Txn>, int) f, {
  int n = 3,
}) {
  final first = txns.isEmpty
      ? mi
      : txns.map((t) => monthIndexOf(t.at)).reduce((a, b) => a < b ? a : b);
  final months = [for (var k = 1; k <= n; k++) mi - k]
      .where((m) => m >= first)
      .toList();
  if (months.isEmpty) return null;
  return months.map((m) => f(txns, m)).reduce((a, b) => a + b) / months.length;
}

/// How many payments in a category, this month against the 3 months before.
class Habit {
  Habit(this.categoryId, this.now, this.before);
  final String categoryId;
  final int now;

  /// Rounded average count over the previous months, or null if none.
  final int? before;
  int get change => now - (before ?? now);
}

List<Habit> habits(Iterable<Txn> txns, int mi, Iterable<String> categoryIds) {
  final now = countByCategory(txns, mi);
  final list = <Habit>[];
  for (final id in categoryIds) {
    final avg = priorAverage(
      txns,
      mi,
      (x, m) => countByCategory(x, m)[id] ?? 0,
    );
    list.add(Habit(id, now[id] ?? 0, avg?.round()));
  }
  list.sort((a, b) {
    final c = b.change.abs().compareTo(a.change.abs());
    return c != 0 ? c : b.now.compareTo(a.now);
  });
  return list;
}

/// Payees by number of successful payments, most frequent first.
List<MapEntry<String, int>> frequentPayees(Iterable<Txn> txns) {
  final m = <String, int>{};
  for (final t in txns.where(
    (t) => t.ok && t.payeeVpa != null && t.kind.isOut,
  )) {
    m[t.payeeVpa!] = (m[t.payeeVpa!] ?? 0) + 1;
  }
  return m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
}

/// Category tiles order: most used in the last 90 days first, then the
/// user's own order.
List<Category> sortedByUse(
  Iterable<Category> cats,
  Iterable<Txn> txns,
  DateTime now,
) {
  final since = now.subtract(const Duration(days: 90));
  final uses = <String, int>{};
  for (final t in txns.where((t) => t.ok && t.at.isAfter(since))) {
    final id = t.kind == TxKind.investment ? t.sub : t.categoryId;
    if (id != null) uses[id] = (uses[id] ?? 0) + 1;
  }
  final list = cats.where((c) => !c.hidden).toList()
    ..sort((a, b) {
      final u = (uses[b.id] ?? 0).compareTo(uses[a.id] ?? 0);
      return u != 0 ? u : a.ord.compareTo(b.ord);
    });
  return list;
}

/// Share of income (or of total outflow when there is no income) that went
/// to investing and to spending, as whole percents.
({int invest, int spend}) investVsSpend(Iterable<Txn> txns, int mi) {
  final inv = investedIn(txns, mi);
  final sp = spentIn(txns, mi);
  final inc = incomeIn(txns, mi);
  final base = inc > 0 ? inc : inv + sp;
  if (base == 0) return (invest: 0, spend: 0);
  return (invest: (inv * 100 / base).round(), spend: (sp * 100 / base).round());
}
