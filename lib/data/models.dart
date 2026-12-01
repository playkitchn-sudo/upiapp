/// Data kept on the phone. Amounts are integer paise; ids are UUIDs.
library;

enum TxKind {
  expense,
  investment,
  lent,
  moneyIn,
  repayment,

  /// "Just fix" in Correct: moves the balance, never counted in Insights.
  adjustIn,
  adjustOut,

  /// Money borrowed from a person (in) and paid back to them (out).
  borrowed,
  repaid;

  bool get isOut =>
      this == expense ||
      this == investment ||
      this == lent ||
      this == repaid ||
      this == adjustOut;

  /// Kinds tied to a person.
  bool get withPerson =>
      this == lent || this == repayment || this == borrowed || this == repaid;
  int sign() => isOut ? -1 : 1;
}

enum TxStatus { success, failed, pending }

/// Where a transaction came from. Kept apart from what the user says it was.
enum TxSource { scan, upiId, payAgain, fixed, manual, correction, sms, setup }

/// For money in: Salary / Received / Cash (Repayment is its own kind).
enum InSource { salary, received, cash }

class Txn {
  Txn({
    required this.id,
    required this.accountId,
    required this.at,
    required this.amountPaise,
    required this.kind,
    this.status = TxStatus.success,
    this.source = TxSource.manual,
    this.categoryId,
    this.sub,
    this.personId,
    this.payeeVpa,
    this.payeeName,
    this.note,
    this.upiRef,
    this.upiTxnId,
    this.rawResponse,
    this.fixedId,
    this.inSource,
  });

  final String id;
  final String accountId;
  DateTime at;
  int amountPaise;
  TxKind kind;
  TxStatus status;
  final TxSource source;
  String? categoryId;

  /// Investment kind id (a category in the investment group).
  String? sub;
  String? personId;
  final String? payeeVpa;
  String? payeeName;
  String? note;
  final String? upiRef;
  final String? upiTxnId;

  /// Exactly what the UPI app returned, for later checks.
  final String? rawResponse;
  String? fixedId;
  InSource? inSource;

  bool get ok => status == TxStatus.success;

  Map<String, Object?> toRow() => {
    'id': id,
    'account_id': accountId,
    'at': at.millisecondsSinceEpoch,
    'amount': amountPaise,
    'kind': kind.name,
    'status': status.name,
    'source': source.name,
    'category_id': categoryId,
    'sub': sub,
    'person_id': personId,
    'payee_vpa': payeeVpa,
    'payee_name': payeeName,
    'note': note,
    'upi_ref': upiRef,
    'upi_txn_id': upiTxnId,
    'raw_response': rawResponse,
    'fixed_id': fixedId,
    'in_source': inSource?.name,
  };

  static Txn fromRow(Map<String, Object?> r) => Txn(
    id: r['id'] as String,
    accountId: r['account_id'] as String,
    at: DateTime.fromMillisecondsSinceEpoch(r['at'] as int),
    amountPaise: r['amount'] as int,
    kind: TxKind.values.byName(r['kind'] as String),
    status: TxStatus.values.byName(r['status'] as String),
    source: TxSource.values.byName(r['source'] as String),
    categoryId: r['category_id'] as String?,
    sub: r['sub'] as String?,
    personId: r['person_id'] as String?,
    payeeVpa: r['payee_vpa'] as String?,
    payeeName: r['payee_name'] as String?,
    note: r['note'] as String?,
    upiRef: r['upi_ref'] as String?,
    upiTxnId: r['upi_txn_id'] as String?,
    rawResponse: r['raw_response'] as String?,
    fixedId: r['fixed_id'] as String?,
    inSource: r['in_source'] == null
        ? null
        : InSource.values.byName(r['in_source'] as String),
  );
}

enum CatGroup { expense, investment }

class Category {
  Category({
    required this.id,
    required this.group,
    required this.name,
    required this.icon,
    this.short,
    this.ord = 0,
    this.hidden = false,
  });

  final String id;
  final CatGroup group;
  String name;

  /// Label on the tile when the name is long ("Misc.").
  String? short;
  String icon;
  int ord;
  bool hidden;

  String get label => short ?? name;

  Map<String, Object?> toRow() => {
    'id': id,
    'grp': group.name,
    'name': name,
    'short': short,
    'icon': icon,
    'ord': ord,
    'hidden': hidden ? 1 : 0,
  };

  static Category fromRow(Map<String, Object?> r) => Category(
    id: r['id'] as String,
    group: CatGroup.values.byName(r['grp'] as String),
    name: r['name'] as String,
    short: r['short'] as String?,
    icon: r['icon'] as String,
    ord: r['ord'] as int,
    hidden: (r['hidden'] as int) == 1,
  );
}

class Person {
  Person({required this.id, required this.name, this.vpa, this.phone});
  final String id;
  String name;

  /// Last UPI ID used to pay them, or one found in their contact card.
  String? vpa;
  String? phone;

  Map<String, Object?> toRow() => {
    'id': id,
    'name': name,
    'vpa': vpa,
    'phone': phone,
  };
  static Person fromRow(Map<String, Object?> r) => Person(
    id: r['id'] as String,
    name: r['name'] as String,
    vpa: r['vpa'] as String?,
    phone: r['phone'] as String?,
  );
}

/// What the app remembers per UPI ID, to pre-select on the next Pay.
class Payee {
  Payee({
    required this.vpa,
    required this.name,
    required this.kind,
    this.categoryId,
    this.sub,
    this.personId,
  });

  final String vpa;
  String name;
  TxKind kind;
  String? categoryId;
  String? sub;
  String? personId;

  Map<String, Object?> toRow() => {
    'vpa': vpa,
    'name': name,
    'kind': kind.name,
    'category_id': categoryId,
    'sub': sub,
    'person_id': personId,
  };

  static Payee fromRow(Map<String, Object?> r) => Payee(
    vpa: r['vpa'] as String,
    name: r['name'] as String,
    kind: TxKind.values.byName(r['kind'] as String),
    categoryId: r['category_id'] as String?,
    sub: r['sub'] as String?,
    personId: r['person_id'] as String?,
  );
}

/// A monthly fixed cost (rent, EMI, subscription).
class FixedItem {
  FixedItem({
    required this.id,
    required this.name,
    required this.amountPaise,
    required this.day,
    required this.startMonth,
    this.months,
    this.payeeVpa,
  });

  final String id;
  String name;
  int amountPaise;

  /// Due day of the month, 1–31 (clamped to the month's last day).
  int day;

  /// First month it applies, as year*12 + (month-1).
  int startMonth;

  /// Number of months it runs; null means no end.
  int? months;
  String? payeeVpa;

  /// Months left including [monthIndex], or null for no end. 0 = finished.
  int? leftAt(int monthIndex) {
    if (months == null) return null;
    final left = months! - (monthIndex - startMonth);
    return left < 0 ? 0 : left;
  }

  bool activeIn(int monthIndex) =>
      monthIndex >= startMonth &&
      (months == null || monthIndex - startMonth < months!);

  Map<String, Object?> toRow() => {
    'id': id,
    'name': name,
    'amount': amountPaise,
    'day': day,
    'start_month': startMonth,
    'months': months,
    'payee_vpa': payeeVpa,
  };

  static FixedItem fromRow(Map<String, Object?> r) => FixedItem(
    id: r['id'] as String,
    name: r['name'] as String,
    amountPaise: r['amount'] as int,
    day: r['day'] as int,
    startMonth: r['start_month'] as int,
    months: r['months'] as int?,
    payeeVpa: r['payee_vpa'] as String?,
  );
}

int monthIndexOf(DateTime d) => d.year * 12 + d.month - 1;
DateTime monthStart(int mi) => DateTime(mi ~/ 12, mi % 12 + 1);
int daysInMonth(int mi) => DateTime(mi ~/ 12, mi % 12 + 2, 0).day;

/// Default categories (Afsal, Nov 28), in tile order until usage takes over.
final List<Category> kDefaultCategories = [
  Category(
    id: 'food',
    group: CatGroup.expense,
    name: 'Food & Groceries',
    icon: 'food',
    ord: 0,
  ),
  Category(
    id: 'transport',
    group: CatGroup.expense,
    name: 'Transport',
    icon: 'transport',
    ord: 1,
  ),
  Category(
    id: 'bills',
    group: CatGroup.expense,
    name: 'Bills & Utilities',
    icon: 'bills',
    ord: 2,
  ),
  Category(
    id: 'shopping',
    group: CatGroup.expense,
    name: 'Shopping',
    icon: 'shopping',
    ord: 3,
  ),
  Category(
    id: 'health',
    group: CatGroup.expense,
    name: 'Health',
    icon: 'health',
    ord: 4,
  ),
  Category(
    id: 'care',
    group: CatGroup.expense,
    name: 'Personal Care',
    icon: 'care',
    ord: 5,
  ),
  Category(
    id: 'ent',
    group: CatGroup.expense,
    name: 'Entertainment & Subscriptions',
    short: 'Entertain. & Subs',
    icon: 'ent',
    ord: 6,
  ),
  Category(
    id: 'edu',
    group: CatGroup.expense,
    name: 'Education',
    icon: 'edu',
    ord: 7,
  ),
  Category(
    id: 'gift',
    group: CatGroup.expense,
    name: 'Family & Gifts',
    icon: 'gift',
    ord: 8,
  ),
  Category(
    id: 'fees',
    group: CatGroup.expense,
    name: 'Fees & Charges',
    icon: 'fees',
    ord: 9,
  ),
  Category(
    id: 'misc',
    group: CatGroup.expense,
    name: 'Miscellaneous',
    short: 'Misc.',
    icon: 'misc',
    ord: 10,
  ),
  // Cash taken out (ATM, counter) counts as spent when withdrawn, since
  // money in hand isn't tracked (Afsal, Dec 1).
  Category(
    id: 'cash',
    group: CatGroup.expense,
    name: 'Cash',
    icon: 'cash',
    ord: 11,
  ),
  Category(
    id: 'sip',
    group: CatGroup.investment,
    name: 'SIP',
    icon: 'sip',
    ord: 0,
  ),
  Category(
    id: 'stocks',
    group: CatGroup.investment,
    name: 'Stocks',
    icon: 'stocks',
    ord: 1,
  ),
  Category(
    id: 'crypto',
    group: CatGroup.investment,
    name: 'Crypto',
    icon: 'crypto',
    ord: 2,
  ),
  Category(
    id: 'gold',
    group: CatGroup.investment,
    name: 'Gold',
    icon: 'gold',
    ord: 3,
  ),
];
