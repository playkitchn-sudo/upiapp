import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

import '../data/db.dart';
import '../data/models.dart';
import '../upi/upi_response.dart';
import '../upi/upi_uri.dart';
import '../logic/stats.dart' as st;
import '../sms/bank_sms_parser.dart';
import 'pay_log.dart';

export 'pay_log.dart';

const _uuid = Uuid();
String newId() => _uuid.v4();

/// A payment about to be handed to the UPI app. Saved before the handoff so a
/// killed app can ask "Did the payment go through?" when it opens again.
class PayDraft {
  PayDraft({
    required this.id,
    required this.vpa,
    required this.name,
    required this.amountPaise,
    required this.kind,
    required this.source,
    required this.startedAt,
    this.categoryId,
    this.sub,
    this.personId,
    this.note,
    this.fixedId,
    this.uri,
  });

  final String id;
  final String vpa;
  final String name;
  final int amountPaise;
  final TxKind kind;
  final TxSource source;
  final DateTime startedAt;
  final String? categoryId, sub, personId, note, fixedId, uri;

  Map<String, Object?> toJson() => {
    'id': id,
    'vpa': vpa,
    'name': name,
    'amount': amountPaise,
    'kind': kind.name,
    'source': source.name,
    'at': startedAt.millisecondsSinceEpoch,
    'cat': categoryId,
    'sub': sub,
    'person': personId,
    'note': note,
    'fixed': fixedId,
  };

  static PayDraft fromJson(Map<String, dynamic> j) => PayDraft(
    id: j['id'] as String,
    vpa: j['vpa'] as String,
    name: j['name'] as String,
    amountPaise: j['amount'] as int,
    kind: TxKind.values.byName(j['kind'] as String),
    source: TxSource.values.byName(j['source'] as String),
    startedAt: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
    categoryId: j['cat'] as String?,
    sub: j['sub'] as String?,
    personId: j['person'] as String?,
    note: j['note'] as String?,
    fixedId: j['fixed'] as String?,
  );
}

/// How Correct records a gap between the app's balance and the bank's.
enum CorrectMode { spent, received, cash, justFix }

/// All app data in memory, written through to the encrypted database.
class AppState extends ChangeNotifier {
  AppState(this.repo, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final Repo repo;
  final DateTime Function() _clock;
  DateTime get now => _clock();

  late List<Txn> txns; // newest first
  late List<Category> categories;
  late List<Person> people;
  late Map<String, Payee> payees;
  late List<FixedItem> fixed;
  late Map<String, String> _s;
  late String accountId;

  /// Every bank account he keeps here; [accountId] is the chosen one.
  late List<BankAccount> accounts;

  Future<void> load() async {
    final snap = await repo.load();
    txns = snap.txns;
    categories = snap.categories;
    people = snap.people;
    payees = {for (final p in snap.payees) p.vpa: p};
    fixed = snap.fixed;
    _s = snap.settings;
    if (snap.accounts.isEmpty) {
      accountId = newId();
      await repo.putAccount(accountId, 'Bank account', null);
      await _set('account_id', accountId);
    } else {
      accountId = _s['account_id'] ?? snap.accounts.first['id'] as String;
    }
    accounts = [
      for (final r in await repo.accountRows())
        BankAccount(
          id: r['id'] as String,
          name: r['name'] as String,
          type: _s['acct_type_${r['id']}'],
        ),
    ];
    if (accounts.isEmpty) {
      accounts = [BankAccount(id: accountId, name: 'Bank account')];
    }
    await _backfillVpas();
    if (_s['backup_since'] == null) {
      await _set('backup_since', '${now.millisecondsSinceEpoch}');
    }
    // Categories added in an update (e.g. Cash) for existing users.
    for (final c in kDefaultCategories) {
      if (categories.every((x) => x.id != c.id)) {
        final n = Category(
          id: c.id,
          group: c.group,
          name: c.name,
          short: c.short,
          icon: c.icon,
          ord: c.ord,
        );
        categories.add(n);
        await repo.putCategory(n);
      }
    }
    notifyListeners();
  }

  /// People added before UPI IDs were stored get the UPI ID of their latest
  /// payment (paid, failed or blocked: it is still their UPI ID).
  Future<void> _backfillVpas() async {
    final taken = {for (final p in people) ?p.vpa?.toLowerCase()};
    final latest = [...txns]..sort((a, b) => b.at.compareTo(a.at));
    for (final p in people.where((p) => p.vpa == null)) {
      final v =
          latest
              .where(
                (t) =>
                    t.personId == p.id &&
                    t.payeeVpa != null &&
                    isValidVpa(t.payeeVpa!),
              )
              .firstOrNull
              ?.payeeVpa ??
          payees.values.where((x) => x.personId == p.id).firstOrNull?.vpa;
      if (v == null || taken.contains(v.toLowerCase())) continue;
      p.vpa = v;
      taken.add(v.toLowerCase());
      await repo.putPerson(p);
    }
  }

  Future<void> _set(String k, String? v) async {
    if (v == null) {
      _s.remove(k);
    } else {
      _s[k] = v;
    }
    await repo.setSetting(k, v);
  }

  // ---- settings ----------------------------------------------------------

  bool get setupDone => _s['setup_done'] == '1';
  String get name => _s['name'] ?? '';
  int get balance => int.tryParse(_s['balance'] ?? '') ?? 0;
  DateTime? get balanceAt => _s['balance_at'] == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(int.parse(_s['balance_at']!));

  /// Monthly spend limit in paise, or null when none is set.
  int? get budget => int.tryParse(_s['budget'] ?? '');
  bool get smsEnabled => _s['sms_enabled'] == '1';

  // ---- payment log (test modes) ----------------------------------------

  /// Every handoff to a UPI app, newest first, at most 300.
  List<PayLogEntry> get payLog => PayLogEntry.decode(_s['pay_log']);

  Future<void> logPayment(PayLogEntry e) async {
    final list = [e, ...payLog];
    await _set('pay_log', PayLogEntry.encode(list.take(300).toList()));
  }

  /// Updates the newest entry (outcome and his Yes/No come after the try).
  Future<void> updateLastLog({String? outcome, String? answer}) async {
    final list = payLog;
    if (list.isEmpty) return;
    if (outcome != null) list.first.outcome = outcome;
    if (answer != null) list.first.answer = answer;
    await _set('pay_log', PayLogEntry.encode(list));
  }

  /// The UPI app's answer for the newest entry.
  Future<void> logResult(UpiResponse r) async {
    final list = payLog;
    if (list.isEmpty) return;
    final e = list.first;
    list[0] = PayLogEntry(
      at: e.at,
      mode: e.mode,
      app: e.app,
      payee: e.payee,
      kind: e.kind,
      amountPaise: e.amountPaise,
      link: e.link,
      resultCode: r.resultCode,
      response: r.raw ?? (r.extras.isEmpty ? null : r.extras.toString()),
      outcome: r.outcome.name,
    );
    await _set('pay_log', PayLogEntry.encode(list));
  }

  Future<void> clearPayLog() => _set('pay_log', null);

  /// Package of the UPI app payments open in, or null for the default.
  String? get upiApp => _s['upi_app'];
  Future<void> setUpiApp(String? package) async {
    await _set('upi_app', package);
    notifyListeners();
  }

  /// Balance masked in the header (for scanning in public).
  /// When the last backup file was saved, if ever.
  DateTime? get lastBackup {
    final v = int.tryParse(_s['last_backup'] ?? '');
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }

  Future<void> markBackedUp() async {
    await _set('last_backup', '${now.millisecondsSinceEpoch}');
    notifyListeners();
  }

  /// Home shows a small reminder after 7 days without a backup (counted
  /// from setup, or from this update for existing users).
  bool get backupDue {
    if (!setupDone) return false;
    final since =
        lastBackup ??
        DateTime.fromMillisecondsSinceEpoch(
          int.tryParse(_s['backup_since'] ?? '') ?? now.millisecondsSinceEpoch,
        );
    return now.difference(since) > const Duration(days: 7);
  }

  /// Fingerprint / face / phone PIN when Pause opens (Afsal, Dec 3).
  bool get appLock => _s['app_lock'] == '1';
  Future<void> setAppLock(bool on) async {
    await _set('app_lock', on ? '1' : null);
    notifyListeners();
  }

  bool get hideBalance => _s['hide_balance'] == '1';
  Future<void> toggleHideBalance() async {
    await _set('hide_balance', hideBalance ? null : '1');
    notifyListeners();
  }

  String? get accountTail => _s['account_tail'];

  // ---- bank accounts -----------------------------------------------------
  // The chosen account's balance is the live one ('balance', 'balance_at',
  // 'account_tail'): every payment, correction and SMS works on it. The
  // others keep theirs in 'bal_<id>' (and 'balat_'/'tail_') until chosen.

  BankAccount get account => accounts.firstWhere(
    (a) => a.id == accountId,
    orElse: () => accounts.first,
  );

  int balanceOf(String id) =>
      id == accountId ? balance : int.tryParse(_s['bal_$id'] ?? '') ?? 0;

  int get accountsTotal => accounts.fold(0, (a, x) => a + balanceOf(x.id));

  /// An account can go when it's not the chosen one and has no payments.
  bool canRemoveAccount(String id) =>
      id != accountId && txns.every((t) => t.accountId != id);

  Future<BankAccount> addAccount(
    String name,
    String? type,
    int balancePaise,
  ) async {
    final a = BankAccount(id: newId(), name: name.trim(), type: type);
    await repo.putAccount(a.id, a.name, null);
    await _set('acct_type_${a.id}', type);
    await _set('bal_${a.id}', '$balancePaise');
    accounts.add(a);
    notifyListeners();
    return a;
  }

  /// Name, type and balance as he types them (setting up, not a payment).
  Future<void> updateAccount(
    BankAccount a, {
    String? name,
    String? type,
    int? balancePaise,
  }) async {
    if (name != null && name.trim().isNotEmpty) {
      a.name = name.trim();
      await repo.putAccount(a.id, a.name, null);
    }
    if (type != null) {
      a.type = type;
      await _set('acct_type_${a.id}', type);
    }
    if (balancePaise != null && balancePaise != balanceOf(a.id)) {
      if (a.id == accountId) {
        await _setBalance(balancePaise);
      } else {
        await _set('bal_${a.id}', '$balancePaise');
      }
    }
    notifyListeners();
  }

  Future<void> removeAccount(BankAccount a) async {
    if (!canRemoveAccount(a.id)) return;
    await repo.deleteAccount(a.id);
    for (final k in ['acct_type_', 'bal_', 'balat_', 'tail_']) {
      await _set('$k${a.id}', null);
    }
    accounts.removeWhere((x) => x.id == a.id);
    notifyListeners();
  }

  /// Makes [id] the account the header shows and payments come from.
  Future<void> chooseAccount(String id) async {
    if (id == accountId || accounts.every((a) => a.id != id)) return;
    final old = accountId;
    await _set('bal_$old', '$balance');
    await _set('balat_$old', _s['balance_at']);
    await _set('tail_$old', _s['account_tail']);
    await _set('balance', _s['bal_$id'] ?? '0');
    await _set('balance_at', _s['balat_$id']);
    await _set('account_tail', _s['tail_$id']);
    for (final k in ['bal_', 'balat_', 'tail_']) {
      await _set('$k$id', null);
    }
    // A bank SMS check was about the old account.
    await _set('sms_check', null);
    await _set('account_id', id);
    accountId = id;
    notifyListeners();
  }

  Future<void> _setBalance(int paise, {DateTime? at}) async {
    await _set('balance', '$paise');
    await _set('balance_at', '${(at ?? now).millisecondsSinceEpoch}');
  }

  Future<void> completeSetup({
    required String name,
    required int balancePaise,
    required int? budgetPaise,
    required bool sms,
    required List<FixedItem> fixedItems,
    String? accountTail,
  }) async {
    if (accountTail != null) await _set('account_tail', accountTail);
    await _set('name', name.trim());
    await _setBalance(balancePaise);
    await _set('budget', budgetPaise?.toString());
    await _set('sms_enabled', sms ? '1' : '0');
    // Bank SMS from before setup are already in the balance just entered.
    await _set('sms_synced_to', '${now.millisecondsSinceEpoch}');
    for (final f in fixedItems) {
      await repo.putFixed(f);
    }
    fixed = [...fixed, ...fixedItems];
    await _set('setup_done', '1');
    notifyListeners();
  }

  Future<void> setBudget(int? paise) async {
    await _set('budget', paise?.toString());
    notifyListeners();
  }

  Future<void> setSmsEnabled(bool on) async {
    await _set('sms_enabled', on ? '1' : '0');
    notifyListeners();
  }

  // ---- derived numbers ---------------------------------------------------

  int get monthIndex => monthIndexOf(now);
  int spentIn(int mi) => st.spentIn(txns, mi);
  int get spentThisMonth => spentIn(monthIndex);
  int? get budgetLeft => budget == null ? null : budget! - spentThisMonth;
  int get daysLeft => daysInMonth(monthIndex) - now.day + 1;
  int get investedThisMonth => st.investedIn(txns, monthIndex);

  /// Investments held from before Pause, per investment type. They don't
  /// touch the bank balance or the budget.
  int holdingBefore(String typeId) =>
      int.tryParse(_s['holding_$typeId'] ?? '') ?? 0;
  Future<void> setHoldingBefore(String typeId, int? paise) async {
    await _set(
      'holding_$typeId',
      paise == null || paise <= 0 ? null : '$paise',
    );
    notifyListeners();
  }

  /// All-time invested, shown on Home (Afsal, Nov 30).
  int get investedTotal => holdings.values.fold(0, (a, b) => a + b);

  /// All-time invested per type: what was held before plus what was paid
  /// in through Pause.
  Map<String, int> get holdings {
    final m = <String, int>{};
    for (final c in categories.where((c) => c.group == CatGroup.investment)) {
      final v = holdingBefore(c.id);
      if (v > 0) m[c.id] = v;
    }
    for (final t in txns) {
      if (t.kind != TxKind.investment || !t.ok || t.sub == null) continue;
      m[t.sub!] = (m[t.sub!] ?? 0) + t.amountPaise;
    }
    return m;
  }

  Map<String, int> get owed => st.owedByPerson(txns, {
    for (final p in people)
      if (owedBefore(p.id) > 0) p.id: owedBefore(p.id),
  });

  Map<String, int> get owing => st.owingByPerson(txns, {
    for (final p in people)
      if (oweBefore(p.id) > 0) p.id: oweBefore(p.id),
  });
  int get owingTotal => owing.values.fold(0, (a, b) => a + b);

  /// What I owed a person from before Pause. Doesn't touch the balance.
  int oweBefore(String personId) =>
      int.tryParse(_s['owe_$personId'] ?? '') ?? 0;
  Future<void> setOweBefore(String personId, int? paise) async {
    await _set('owe_$personId', paise == null || paise <= 0 ? null : '$paise');
    notifyListeners();
  }

  /// What a person owed from before Pause (an old loan, or work done for
  /// them). It doesn't touch the bank balance.
  int owedBefore(String personId) =>
      int.tryParse(_s['owed_$personId'] ?? '') ?? 0;
  Future<void> setOwedBefore(String personId, int? paise) async {
    await _set('owed_$personId', paise == null || paise <= 0 ? null : '$paise');
    notifyListeners();
  }

  int get owedTotal => owed.values.fold(0, (a, b) => a + b);

  Category? category(String? id) {
    if (id == null) return null;
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  Person? person(String? id) {
    if (id == null) return null;
    for (final p in people) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// The person this UPI ID belongs to, if it was ever used for them.
  Person? personByVpa(String? vpa) {
    final v = vpa?.trim().toLowerCase();
    if (v == null || v.isEmpty) return null;
    for (final p in people) {
      if (p.vpa?.toLowerCase() == v) return p;
    }
    return null;
  }

  /// Stores a UPI ID against a person. One UPI ID belongs to one person.
  Future<void> linkVpa(String? personId, String? vpa) async {
    final v = vpa?.trim();
    final p = person(personId);
    if (p == null || v == null || v.isEmpty || p.vpa == v) return;
    for (final o in people) {
      if (o.id != p.id && o.vpa?.toLowerCase() == v.toLowerCase()) {
        o.vpa = null;
        await repo.putPerson(o);
      }
    }
    p.vpa = v;
    await repo.putPerson(p);
    notifyListeners();
  }

  List<Category> tiles(CatGroup g) =>
      st.sortedByUse(categories.where((c) => c.group == g), txns, now);

  /// People for the Lent picker: those who owe most first, then the rest.
  List<Person> get peopleSorted {
    final o = owed;
    return [...people]..sort((a, b) => (o[b.id] ?? 0).compareTo(o[a.id] ?? 0));
  }

  /// Fixed items that apply this month, with whether each is paid.
  List<({FixedItem item, Txn? paid})> fixedThisMonth([int? mi]) {
    final m = mi ?? monthIndex;
    return [
      for (final f in fixed.where((f) => f.activeIn(m)))
        (
          item: f,
          paid: txns
              .where(
                (t) => t.ok && t.fixedId == f.id && monthIndexOf(t.at) == m,
              )
              .firstOrNull,
        ),
    ]..sort((a, b) => a.item.day.compareTo(b.item.day));
  }

  // ---- pending handoff ---------------------------------------------------

  PayDraft? get pending => _s['pending'] == null
      ? null
      : PayDraft.fromJson(jsonDecode(_s['pending']!) as Map<String, dynamic>);

  Future<void> setPending(PayDraft? d) =>
      _set('pending', d == null ? null : jsonEncode(d.toJson()));

  // ---- recording ---------------------------------------------------------

  Future<void> _addTxn(Txn t) async {
    await repo.putTxn(t);
    txns.insert(0, t);
    txns.sort((a, b) => b.at.compareTo(a.at));
    if (t.ok) await _setBalance(balance + t.kind.sign() * t.amountPaise);
  }

  Future<void> _remember(
    String vpa,
    String name,
    TxKind kind,
    String? cat,
    String? sub,
    String? person,
  ) async {
    final p = Payee(
      vpa: vpa,
      name: name,
      kind: kind,
      categoryId: cat,
      sub: sub,
      personId: person,
    );
    payees[vpa] = p;
    await repo.putPayee(p);
  }

  /// Records the outcome of a UPI handoff. A failed payment is kept (struck
  /// through in History) but does not move money.
  Future<Txn> recordPayment(
    PayDraft d, {
    required bool success,
    String? upiRef,
    String? upiTxnId,
    String? raw,
  }) async {
    final t = Txn(
      id: d.id,
      accountId: accountId,
      at: now,
      amountPaise: d.amountPaise,
      kind: d.kind,
      status: success ? TxStatus.success : TxStatus.failed,
      source: d.source,
      categoryId: d.kind == TxKind.expense ? d.categoryId : null,
      sub: d.kind == TxKind.investment ? d.sub : null,
      personId: d.kind.withPerson ? d.personId : null,
      payeeVpa: d.vpa,
      payeeName: d.name,
      note: d.note,
      upiRef: upiRef,
      upiTxnId: upiTxnId,
      rawResponse: raw,
      fixedId: d.fixedId,
    );
    await _addTxn(t);
    await _remember(d.vpa, d.name, d.kind, d.categoryId, d.sub, d.personId);
    if (d.kind.withPerson) await linkVpa(d.personId, d.vpa);
    if (d.fixedId != null && success) {
      final f = fixed.where((x) => x.id == d.fixedId).firstOrNull;
      if (f != null && f.payeeVpa != d.vpa) {
        f.payeeVpa = d.vpa;
        await repo.putFixed(f);
      }
    }
    await setPending(null);
    notifyListeners();
    return t;
  }

  /// Edit payment: changes save as you tap, and update what the app
  /// remembers for that payee. Balance is unaffected (same amount and money
  /// direction for expense/investment/lent).
  Future<void> updatePayment(
    Txn t, {
    TxKind? kind,
    String? categoryId,
    String? sub,
    String? personId,
    String? note,
    int? amountPaise,
  }) async {
    // A changed amount moves the balance by the difference; spending and
    // the budget follow from the payment itself.
    if (amountPaise != null &&
        amountPaise > 0 &&
        amountPaise != t.amountPaise) {
      final was = t.amountPaise;
      t.amountPaise = amountPaise;
      if (t.ok)
        await _setBalance(balance + t.kind.sign() * (amountPaise - was));
    }
    if (kind != null) t.kind = kind;
    t.categoryId = t.kind == TxKind.expense
        ? (categoryId ?? t.categoryId ?? 'misc')
        : null;
    t.sub = t.kind == TxKind.investment ? (sub ?? t.sub) : null;
    t.personId = t.kind.withPerson ? (personId ?? t.personId) : null;
    if (note != null) t.note = note.trim().isEmpty ? null : note.trim();
    await repo.putTxn(t);
    if (t.payeeVpa != null) {
      await _remember(
        t.payeeVpa!,
        t.payeeName ?? t.payeeVpa!,
        t.kind,
        t.categoryId,
        t.sub,
        t.personId,
      );
      if (t.kind.withPerson) {
        await linkVpa(t.personId, t.payeeVpa);
      }
    }
    notifyListeners();
  }

  /// Add money: salary, received, cash, or a repayment from someone.
  Future<void> addMoney(
    int paise, {
    InSource? from,
    String? repaidBy,
    String? borrowedFrom,
    String? note,
  }) async {
    final who = repaidBy ?? borrowedFrom;
    await _addTxn(
      Txn(
        id: newId(),
        accountId: accountId,
        at: now,
        amountPaise: paise,
        kind: repaidBy != null
            ? TxKind.repayment
            : borrowedFrom != null
            ? TxKind.borrowed
            : TxKind.moneyIn,
        inSource: who != null ? null : (from ?? InSource.received),
        personId: who,
        note: note?.trim().isEmpty ?? true ? null : note!.trim(),
        payeeName: who != null ? person(who)?.name : null,
      ),
    );
    notifyListeners();
  }

  /// Sets the balance to what the bank shows and records the gap.
  Future<void> correctBalance(
    int bankPaise,
    CorrectMode mode, {
    String? categoryId,
    TxKind spentAs = TxKind.expense,
    String? sub,
    String? personId,
  }) async {
    final gap = bankPaise - balance;
    if (gap == 0) return;
    // A payment made outside the app (e.g. to a person) can be recorded as
    // an expense, an investment or money lent.
    final kind = switch (mode) {
      CorrectMode.spent => spentAs,
      CorrectMode.received => TxKind.moneyIn,
      CorrectMode.cash => TxKind.expense,
      CorrectMode.justFix => gap < 0 ? TxKind.adjustOut : TxKind.adjustIn,
    };
    final t = Txn(
      id: newId(),
      accountId: accountId,
      at: now,
      amountPaise: gap.abs(),
      kind: kind,
      source: TxSource.correction,
      categoryId: mode == CorrectMode.cash
          ? 'cash'
          : kind == TxKind.expense
          ? (categoryId ?? 'misc')
          : null,
      payeeName: mode == CorrectMode.cash ? 'Cash withdrawn' : null,
      sub: kind == TxKind.investment ? sub : null,
      personId: kind.withPerson ? personId : null,
      inSource: kind == TxKind.moneyIn ? InSource.received : null,
    );
    await repo.putTxn(t);
    txns.insert(0, t);
    txns.sort((a, b) => b.at.compareTo(a.at));
    await _setBalance(bankPaise);
    notifyListeners();
  }

  // ---- categories, people, fixed ----------------------------------------

  Future<Category> addCategory(CatGroup g, String name) async {
    final maxOrd = categories
        .where((c) => c.group == g)
        .fold(-1, (a, c) => c.ord > a ? c.ord : a);
    final c = Category(
      id: newId(),
      group: g,
      name: name.trim(),
      icon: 'custom',
      ord: maxOrd + 1,
    );
    categories.add(c);
    await repo.putCategory(c);
    notifyListeners();
    return c;
  }

  /// Removing hides it, so past payments keep their category.
  Future<void> hideCategory(Category c) async {
    if (categories.where((x) => x.group == c.group && !x.hidden).length <= 1)
      return;
    c.hidden = true;
    await repo.putCategory(c);
    notifyListeners();
  }

  Future<Person> addPerson(String name, {String? vpa, String? phone}) async {
    final p = Person(id: newId(), name: name.trim(), vpa: vpa, phone: phone);
    people.add(p);
    await repo.putPerson(p);
    notifyListeners();
    return p;
  }

  /// The person for a picked contact: matched by UPI ID, then phone, then
  /// name, filling in what the contact card adds; otherwise a new person.
  Future<Person> personFromContact(
    String name, {
    String? phone,
    String? vpa,
  }) async {
    String digits(String? x) {
      final d = (x ?? '').replaceAll(RegExp(r'\D'), '');
      return d.length > 10 ? d.substring(d.length - 10) : d;
    }

    final ph = digits(phone);
    final p =
        personByVpa(vpa) ??
        (ph.length < 10
            ? null
            : people.where((x) => digits(x.phone) == ph).firstOrNull) ??
        people
            .where((x) => x.name.toLowerCase() == name.trim().toLowerCase())
            .firstOrNull;
    if (p == null) return addPerson(name, vpa: vpa, phone: phone);
    var changed = false;
    if (p.phone == null && phone != null) {
      p.phone = phone;
      changed = true;
    }
    if (changed) await repo.putPerson(p);
    if (p.vpa == null && vpa != null) await linkVpa(p.id, vpa);
    if (changed) notifyListeners();
    return p;
  }

  Future<void> putFixed(FixedItem f) async {
    final i = fixed.indexWhere((x) => x.id == f.id);
    if (i < 0) {
      fixed.add(f);
    } else {
      fixed[i] = f;
    }
    await repo.putFixed(f);
    notifyListeners();
  }

  Future<void> deleteFixed(FixedItem f) async {
    fixed.removeWhere((x) => x.id == f.id);
    await repo.deleteFixed(f.id);
    notifyListeners();
  }

  // ---- bank SMS ----------------------------------------------------------

  DateTime? get smsSyncedTo => _s['sms_synced_to'] == null
      ? null
      : DateTime.fromMillisecondsSinceEpoch(int.parse(_s['sms_synced_to']!));

  /// Folds new bank SMS into the app:
  /// - only SMS naming the one tracked bank account count (learned from the
  ///   first SMS naming an account; card alerts never name one). SMS naming
  ///   no account are ignored, so promotions can't move the balance;
  /// - nothing runs while a payment handoff is open, so its own bank SMS is
  ///   matched after it is recorded rather than counted as a second expense;
  /// - an unmatched debit close to an unpaid fixed cost (amount ±5%, day ±3)
  ///   pays that fixed cost;
  /// - a refund credit is not income;
  /// - a debit matching an in-app payment (UPI ref, or same amount within
  ///   3 h) is not counted twice;
  /// - unmatched debits/credits become transactions (source sms) and move
  ///   the balance;
  /// - an "Avl Bal" newer than the current balance replaces it.
  Future<int> applySms(List<BankSms> messages) async {
    if (pending != null) return 0;
    final sorted = [...messages]..sort((a, b) => a.at.compareTo(b.at));
    var synced = smsSyncedTo;
    var added = 0;
    for (final m in sorted) {
      if (synced != null && !m.at.isAfter(synced)) continue;
      synced = m.at;
      final tail = m.accountTail;
      if (tail == null) continue;
      if (accountTail == null) {
        // With several accounts, an SMS can't tell whose it is until the
        // chosen account's digits are known (from its own setup).
        if (accounts.length > 1) continue;
        await _set('account_tail', tail);
      }
      final a = accountTail!;
      if (!(a.endsWith(tail) || tail.endsWith(a))) continue;
      // Bank SMS can't be relied on (Afsal, Nov 30): a lower bank balance
      // is taken, a higher one is only flagged for him to check.
      final newer = balanceAt == null || m.at.isAfter(balanceAt!);
      if (m.direction == null) {
        if (m.balancePaise != null && newer) await _smsBalance(m);
        continue;
      }
      final debit = m.direction == SmsDirection.debit;
      if (!debit) {
        // Money in is never added from an SMS; he checks it on Correct.
        if (newer) {
          await _smsBalance(
            m,
            expected: m.balancePaise ?? balance + m.amountPaise,
          );
        }
        continue;
      }
      final match = await _matchAppPayment(m);
      if (match == null) {
        final fx = _matchFixed(m);
        final t = Txn(
          id: newId(),
          accountId: accountId,
          at: m.at,
          amountPaise: m.amountPaise,
          kind: TxKind.expense,
          source: TxSource.sms,
          categoryId: fx?.cat ?? 'misc',
          payeeName: fx?.item.name ?? m.counterparty,
          upiRef: m.upiRef,
          fixedId: fx?.item.id,
        );
        await repo.putTxn(t);
        txns.add(t);
        added++;
        if (newer && m.balancePaise == null) {
          await _setBalance(balance - t.amountPaise, at: m.at);
        }
      }
      if (newer && m.balancePaise != null) await _smsBalance(m);
    }
    txns.sort((a, b) => b.at.compareTo(a.at));
    if (synced != null)
      await _set('sms_synced_to', '${synced.millisecondsSinceEpoch}');
    notifyListeners();
    return added;
  }

  /// Takes an SMS balance when it is lower than Pause's; a higher one is
  /// kept in [smsCheck] for him to look at, and the balance is left alone.
  Future<void> _smsBalance(BankSms m, {int? expected}) async {
    final v = expected ?? m.balancePaise!;
    if (v < balance) {
      await _setBalance(v, at: m.at);
    } else if (v > balance) {
      await _set('sms_check', '$v');
    }
  }

  /// A higher bank balance seen in an SMS, waiting for him to check.
  int? get smsCheck => int.tryParse(_s['sms_check'] ?? '');
  Future<void> clearSmsCheck() async {
    await _set('sms_check', null);
    notifyListeners();
  }

  /// An unpaid fixed cost this SMS debit pays: amount within 5%, day within 3.
  ({FixedItem item, String cat})? _matchFixed(BankSms m) {
    final mi = monthIndexOf(m.at);
    for (final f in fixedThisMonth(mi)) {
      if (f.paid != null) continue;
      final it = f.item;
      if ((m.amountPaise - it.amountPaise).abs() * 20 > it.amountPaise)
        continue;
      if ((m.at.day - it.day).abs() > 3) continue;
      final last = txns
          .where((t) => t.fixedId == it.id && t.categoryId != null)
          .firstOrNull;
      return (item: it, cat: last?.categoryId ?? 'bills');
    }
    return null;
  }

  Future<Txn?> _matchAppPayment(BankSms m) async {
    for (final t in txns) {
      if (!t.ok ||
          !t.kind.isOut ||
          t.source == TxSource.sms ||
          t.source == TxSource.correction)
        continue;
      if (m.upiRef != null && (t.upiRef == m.upiRef || t.upiTxnId == m.upiRef))
        return t;
    }
    // By amount and time. A payment recorded on Correct (e.g. one made
    // outside the app) counts too, so its late bank SMS isn't added twice.
    for (final t in txns) {
      if (!t.ok || !t.kind.isOut || t.source == TxSource.sms) continue;
      if (t.amountPaise == m.amountPaise &&
          t.at.difference(m.at).abs() <= const Duration(hours: 3)) {
        // Not already matched by an earlier SMS.
        final used = _s['sms_matched']?.split(',') ?? const [];
        if (used.contains(t.id)) continue;
        await _set(
          'sms_matched',
          [
            ...used.length > 200 ? used.sublist(used.length - 200) : used,
            t.id,
          ].join(','),
        );
        return t;
      }
    }
    return null;
  }

  Future<void> reloadAfterRestore() => load();
}

/// Gives widgets access to [AppState] and rebuilds them when it changes.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
    : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static AppState read(BuildContext context) =>
      (context.getElementForInheritedWidgetOfExactType<AppScope>()!.widget
              as AppScope)
          .notifier!;
}

/// One bank account. Its balance lives in [AppState.balanceOf].
class BankAccount {
  BankAccount({required this.id, required this.name, this.type});
  final String id;
  String name;

  /// Savings, Current, Salary, NRE, NRO; null for the first account until
  /// he sets it.
  String? type;
}
