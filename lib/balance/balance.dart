/// The running balance, kept from two sources: manual entry/correction and
/// (optionally) bank SMS alerts read on the phone.
library;

import '../sms/bank_sms_parser.dart';

enum BalanceSource { manual, sms, app }

/// A payment made through this app, kept briefly so the bank's SMS for the
/// same payment isn't counted twice.
class AppPayment {
  const AppPayment({required this.amountPaise, required this.at, this.ref});
  final int amountPaise;
  final DateTime at;
  final String? ref;

  Map<String, dynamic> toJson() => {
    'a': amountPaise,
    't': at.toIso8601String(),
    'r': ref,
  };
  static AppPayment fromJson(Map<String, dynamic> j) => AppPayment(
    amountPaise: j['a'] as int,
    at: DateTime.parse(j['t'] as String),
    ref: j['r'] as String?,
  );
}

/// A bank SMS transaction that no in-app payment explains: money that moved
/// outside the app. Shown for categorising later.
class SmsEntry {
  const SmsEntry({
    required this.direction,
    required this.amountPaise,
    required this.at,
    this.counterparty,
    this.ref,
  });
  final SmsDirection direction;
  final int amountPaise;
  final DateTime at;
  final String? counterparty;
  final String? ref;

  Map<String, dynamic> toJson() => {
    'd': direction.name,
    'a': amountPaise,
    't': at.toIso8601String(),
    'c': counterparty,
    'r': ref,
  };
  static SmsEntry fromJson(Map<String, dynamic> j) => SmsEntry(
    direction: SmsDirection.values.byName(j['d'] as String),
    amountPaise: j['a'] as int,
    at: DateTime.parse(j['t'] as String),
    counterparty: j['c'] as String?,
    ref: j['r'] as String?,
  );
}

class BalanceState {
  const BalanceState({
    this.balancePaise,
    this.updatedAt,
    this.source = BalanceSource.manual,
    this.smsEnabled = false,
    this.accountTail,
    this.smsSyncedTo,
    this.appPayments = const [],
    this.untracked = const [],
  });

  final int? balancePaise;
  final DateTime? updatedAt;
  final BalanceSource source;
  final bool smsEnabled;

  /// The one bank account tracked (last digits). Learned from the first
  /// SMS that names one, changeable later.
  final String? accountTail;

  /// Newest SMS time already read.
  final DateTime? smsSyncedTo;
  final List<AppPayment> appPayments;
  final List<SmsEntry> untracked;

  bool get hasBalance => balancePaise != null;

  BalanceState copyWith({
    int? balancePaise,
    DateTime? updatedAt,
    BalanceSource? source,
    bool? smsEnabled,
    String? accountTail,
    DateTime? smsSyncedTo,
    List<AppPayment>? appPayments,
    List<SmsEntry>? untracked,
  }) => BalanceState(
    balancePaise: balancePaise ?? this.balancePaise,
    updatedAt: updatedAt ?? this.updatedAt,
    source: source ?? this.source,
    smsEnabled: smsEnabled ?? this.smsEnabled,
    accountTail: accountTail ?? this.accountTail,
    smsSyncedTo: smsSyncedTo ?? this.smsSyncedTo,
    appPayments: appPayments ?? this.appPayments,
    untracked: untracked ?? this.untracked,
  );

  Map<String, dynamic> toJson() => {
    'balance': balancePaise,
    'updatedAt': updatedAt?.toIso8601String(),
    'source': source.name,
    'smsEnabled': smsEnabled,
    'accountTail': accountTail,
    'smsSyncedTo': smsSyncedTo?.toIso8601String(),
    'appPayments': appPayments.map((e) => e.toJson()).toList(),
    'untracked': untracked.map((e) => e.toJson()).toList(),
  };

  static BalanceState fromJson(Map<String, dynamic> j) => BalanceState(
    balancePaise: j['balance'] as int?,
    updatedAt: j['updatedAt'] == null
        ? null
        : DateTime.parse(j['updatedAt'] as String),
    source: BalanceSource.values.byName((j['source'] as String?) ?? 'manual'),
    smsEnabled: (j['smsEnabled'] as bool?) ?? false,
    accountTail: j['accountTail'] as String?,
    smsSyncedTo: j['smsSyncedTo'] == null
        ? null
        : DateTime.parse(j['smsSyncedTo'] as String),
    appPayments: [
      for (final e in (j['appPayments'] as List?) ?? const [])
        AppPayment.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
    untracked: [
      for (final e in (j['untracked'] as List?) ?? const [])
        SmsEntry.fromJson(Map<String, dynamic>.from(e as Map)),
    ],
  );
}

/// Sets the balance by hand (first setup or correction).
BalanceState setManual(BalanceState s, int paise, DateTime now) => s.copyWith(
  balancePaise: paise,
  updatedAt: now,
  source: BalanceSource.manual,
);

/// Records a successful payment made through the app.
BalanceState applyAppPayment(
  BalanceState s,
  int paise,
  DateTime at, {
  String? ref,
}) {
  final recent = [
    ...s.appPayments,
    AppPayment(amountPaise: paise, at: at, ref: ref),
  ];
  return BalanceState(
    balancePaise: s.balancePaise == null ? null : s.balancePaise! - paise,
    updatedAt: s.balancePaise == null ? s.updatedAt : at,
    source: s.balancePaise == null ? s.source : BalanceSource.app,
    smsEnabled: s.smsEnabled,
    accountTail: s.accountTail,
    smsSyncedTo: s.smsSyncedTo,
    appPayments: recent.length > 100
        ? recent.sublist(recent.length - 100)
        : recent,
    untracked: s.untracked,
  );
}

const _matchWindow = Duration(hours: 3);

/// Folds newly read bank SMS into the balance.
///
/// - Only the tracked account counts (learned from the first SMS naming one).
/// - A debit matching an in-app payment (UPI ref, or same amount within 3 h)
///   is not subtracted again.
/// - Anything unmatched moves the balance and is kept as untracked.
/// - An "Avl Bal" figure newer than the current balance replaces it.
/// - SMS older than the last manual correction never move the balance.
BalanceState applySms(BalanceState s, List<BankSms> messages) {
  final sorted = [...messages]..sort((a, b) => a.at.compareTo(b.at));
  var balance = s.balancePaise;
  var updatedAt = s.updatedAt;
  var source = s.source;
  var account = s.accountTail;
  var syncedTo = s.smsSyncedTo;
  final payments = [...s.appPayments];
  final untracked = [...s.untracked];

  for (final m in sorted) {
    if (syncedTo != null && !m.at.isAfter(syncedTo)) continue;
    syncedTo = m.at;
    if (m.accountTail != null) {
      account ??= m.accountTail;
      if (!_sameAccount(account, m.accountTail!)) continue;
    }

    var matched = false;
    if (m.direction == SmsDirection.debit) {
      final i = payments.indexWhere(
        (p) =>
            (m.upiRef != null && p.ref != null && p.ref == m.upiRef) ||
            (p.amountPaise == m.amountPaise &&
                m.at.difference(p.at).abs() <= _matchWindow),
      );
      if (i >= 0) {
        payments.removeAt(i);
        matched = true;
      }
    }
    if (!matched) {
      untracked.add(
        SmsEntry(
          direction: m.direction,
          amountPaise: m.amountPaise,
          at: m.at,
          counterparty: m.counterparty,
          ref: m.upiRef,
        ),
      );
    }

    final newer = updatedAt == null || m.at.isAfter(updatedAt);
    if (!newer) continue;
    if (m.balancePaise != null) {
      balance = m.balancePaise;
      updatedAt = m.at;
      source = BalanceSource.sms;
    } else if (!matched && balance != null) {
      balance += m.direction == SmsDirection.debit
          ? -m.amountPaise
          : m.amountPaise;
      updatedAt = m.at;
      source = BalanceSource.sms;
    }
  }

  return BalanceState(
    balancePaise: balance,
    updatedAt: updatedAt,
    source: source,
    smsEnabled: s.smsEnabled,
    accountTail: account,
    smsSyncedTo: syncedTo,
    appPayments: payments,
    untracked: untracked,
  );
}

/// Banks mask differently ("901" vs "4901"); compare the shorter tail.
bool _sameAccount(String a, String b) => a.endsWith(b) || b.endsWith(a);
