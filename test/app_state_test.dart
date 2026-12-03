import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:upispendtracker/data/db.dart';
import 'package:upispendtracker/data/models.dart';
import 'package:upispendtracker/sms/bank_sms_parser.dart';
import 'package:upispendtracker/logic/stats.dart' as st;
import 'package:upispendtracker/state/app_state.dart';

late DateTime clock;

Future<AppState> fresh() async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(
    '${Directory.systemTemp.createTempSync('pz').path}/t.db',
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) => createSchema(db),
    ),
  );
  final s = AppState(Repo(db), clock: () => clock);
  await s.load();
  await s.completeSetup(
    name: 'Afsal',
    balancePaise: 1845000,
    budgetPaise: 1000000,
    sms: true,
    fixedItems: [],
  );
  return s;
}

PayDraft draft(
  AppState s,
  int paise, {
  TxKind kind = TxKind.expense,
  String cat = 'food',
  String vpa = 'tea@oksbi',
  String? sub,
}) => PayDraft(
  id: newId(),
  vpa: vpa,
  name: 'Sharma Tea',
  amountPaise: paise,
  kind: kind,
  source: TxSource.scan,
  startedAt: s.now,
  categoryId: cat,
  sub: sub,
);

void main() {
  setUp(() => clock = DateTime(2026, 11, 16, 10));

  test('expense lowers balance and budget; failed moves nothing', () async {
    final s = await fresh();
    await s.recordPayment(draft(s, 65000), success: true);
    expect(s.balance, 1845000 - 65000);
    expect(s.budgetLeft, 1000000 - 65000);
    await s.recordPayment(draft(s, 99900), success: false);
    expect(s.balance, 1845000 - 65000);
    expect(s.txns.first.status, TxStatus.failed);
    expect(s.daysLeft, 15);
  });

  test(
    'investment and lent lower balance but not budget; repayment reduces owed',
    () async {
      final s = await fresh();
      final p = await s.addPerson('Rahul');
      await s.recordPayment(
        draft(s, 500000, kind: TxKind.investment)..toString(),
        success: true,
      );
      final lent = PayDraft(
        id: newId(),
        vpa: 'rahul@ybl',
        name: 'Rahul',
        amountPaise: 150000,
        kind: TxKind.lent,
        source: TxSource.scan,
        startedAt: s.now,
        personId: p.id,
      );
      await s.recordPayment(lent, success: true);
      expect(s.spentThisMonth, 0);
      expect(s.investedThisMonth, 500000);
      expect(s.owedTotal, 150000);
      await s.addMoney(50000, repaidBy: p.id);
      expect(s.owedTotal, 100000);
      expect(s.balance, 1845000 - 500000 - 150000 + 50000);
    },
  );

  test('payee memory pre-selects the last type and category', () async {
    final s = await fresh();
    await s.recordPayment(draft(s, 4000, cat: 'transport'), success: true);
    expect(s.payees['tea@oksbi']!.categoryId, 'transport');
    await s.updatePayment(s.txns.first, categoryId: 'food');
    expect(s.payees['tea@oksbi']!.categoryId, 'food');
  });

  test('correct: spent counts in budget, just fix does not', () async {
    final s = await fresh();
    await s.correctBalance(1790000, CorrectMode.spent, categoryId: 'shopping');
    expect(s.balance, 1790000);
    expect(s.spentThisMonth, 55000);
    await s.correctBalance(1800000, CorrectMode.justFix);
    expect(s.balance, 1800000);
    expect(s.spentThisMonth, 55000);
    expect(s.txns.first.kind, TxKind.adjustIn);
  });

  test(
    'fixed costs count only once paid, and end after their months',
    () async {
      final s = await fresh();
      final f = FixedItem(
        id: newId(),
        name: 'Rent',
        amountPaise: 1200000,
        day: 5,
        startMonth: s.monthIndex,
        months: 2,
      );
      await s.putFixed(f);
      expect(s.fixedThisMonth().single.paid, isNull);
      expect(s.spentThisMonth, 0);
      await s.recordPayment(
        PayDraft(
          id: newId(),
          vpa: 'owner@ybl',
          name: 'Rent',
          amountPaise: 1200000,
          kind: TxKind.expense,
          source: TxSource.fixed,
          startedAt: s.now,
          categoryId: 'bills',
          fixedId: f.id,
        ),
        success: true,
      );
      expect(s.fixedThisMonth().single.paid, isNotNull);
      expect(s.spentThisMonth, 1200000);
      expect(f.payeeVpa, 'owner@ybl');
      expect(s.fixedThisMonth(s.monthIndex + 1).length, 1);
      expect(s.fixedThisMonth(s.monthIndex + 2), isEmpty);
    },
  );

  test('SMS: matching debit not counted twice; outside payment added; a higher balance is only flagged', () async {
    final s = await fresh();
    await s.recordPayment(draft(s, 25000), success: true);
    BankSms sms(SmsDirection d, int p, int min, {int? bal}) => BankSms(
      direction: d,
      amountPaise: p,
      at: clock.add(Duration(minutes: min)),
      sender: 'VM-HDFCBK',
      balancePaise: bal,
      accountTail: '1234',
    );
    var added = await s.applySms([sms(SmsDirection.debit, 25000, 1)]);
    expect(added, 0);
    expect(s.balance, 1845000 - 25000);
    added = await s.applySms([sms(SmsDirection.debit, 40000, 5)]);
    expect(added, 1);
    expect(s.balance, 1845000 - 65000);
    expect(s.txns.first.source, TxSource.sms);
    // SMS isn't trusted for money in: the balance stays, he's asked to check.
    await s.applySms([sms(SmsDirection.credit, 100000, 9, bal: 2000000)]);
    expect(s.balance, 1845000 - 65000);
    expect(s.smsCheck, 2000000);
    await s.clearSmsCheck();
    // A lower SMS balance is taken.
    await s.applySms([sms(SmsDirection.debit, 1000, 10, bal: 1700000)]);
    expect(s.balance, 1700000);
    expect(s.smsCheck, isNull);
    // Re-reading old messages does nothing.
    added = await s.applySms([sms(SmsDirection.debit, 40000, 5)]);
    expect(added, 0);
    // Other account ignored.
    final other = BankSms(
      direction: SmsDirection.debit,
      amountPaise: 999,
      at: clock.add(const Duration(minutes: 20)),
      sender: 'VM-HDFCBK',
      accountTail: '9999',
    );
    expect(await s.applySms([other]), 0);
  });

  test('pending draft survives as a setting', () async {
    final s = await fresh();
    await s.setPending(draft(s, 100));
    expect(s.pending!.amountPaise, 100);
    await s.setPending(null);
    expect(s.pending, isNull);
  });

  BankSms bank(
    SmsDirection d,
    int p,
    Duration after, {
    String? tail = '1234',
    bool refund = false,
  }) => BankSms(
    direction: d,
    amountPaise: p,
    at: clock.add(after),
    sender: 'VM-HDFCBK',
    accountTail: tail,
    refund: refund,
  );

  test(
    'SMS during an open handoff waits, then matches the recorded payment',
    () async {
      final s = await fresh();
      final d = draft(s, 25000);
      await s.setPending(d);
      final debit = bank(SmsDirection.debit, 25000, const Duration(minutes: 1));
      expect(await s.applySms([debit]), 0);
      expect(s.balance, 1845000);
      await s.recordPayment(d, success: true);
      expect(await s.applySms([debit]), 0);
      expect(s.balance, 1845000 - 25000);
    },
  );

  test('SMS naming no account (promotions) never move money', () async {
    final s = await fresh();
    expect(
      await s.applySms([
        bank(
          SmsDirection.credit,
          500000,
          const Duration(minutes: 1),
          tail: null,
        ),
      ]),
      0,
    );
    expect(s.balance, 1845000);
    expect(s.accountTail, isNull);
  });

  test('SMS: auto-debit pays a fixed cost; refund is not income', () async {
    final s = await fresh();
    clock = DateTime(2026, 12, 4, 9);
    await s.putFixed(
      FixedItem(
        id: 'rent',
        name: 'Rent',
        amountPaise: 900000,
        day: 5,
        startMonth: s.monthIndex,
      ),
    );
    expect(
      await s.applySms([
        bank(SmsDirection.debit, 900000, const Duration(minutes: 1)),
      ]),
      1,
    );
    expect(s.fixedThisMonth().single.paid, isNotNull);
    expect(s.txns.first.payeeName, 'Rent');
    await s.applySms([
      bank(
        SmsDirection.credit,
        150000,
        const Duration(minutes: 2),
        refund: true,
      ),
    ]);
    // Money in from an SMS is never added; it's flagged to check instead.
    expect(s.txns.first.kind, TxKind.expense);
    expect(s.smsCheck, s.balance + 150000);
    expect(st.incomeIn(s.txns, s.monthIndex), 0);
  });

  test(
    'restore refuses unknown columns and keeps device-only settings out',
    () async {
      final s = await fresh();
      await s.recordPayment(draft(s, 25000), success: true);
      final dump = await s.repo.dump();
      final bad = {
        ...dump,
        'txns': [
          {...dump['txns']!.first, 'amount) VALUES(1);--': 1},
        ],
      };
      expect(() => s.repo.restore(bad), throwsFormatException);
      expect((await s.repo.dump())['txns']!.length, 1); // untouched
      await s.setPending(draft(s, 100));
      final withPending = await s.repo.dump();
      await s.setPending(null);
      await s.repo.restore(withPending);
      await s.reloadAfterRestore();
      expect(s.pending, isNull);
      expect(s.txns.length, 1);
    },
  );

  test('a UPI ID used for a person is stored both ways', () async {
    final s = await fresh();
    final ravi = await s.addPerson('Ravi');
    final d = draft(s, 50000, kind: TxKind.lent, vpa: 'ravi@okaxis');
    await s.recordPayment(
      PayDraft(
        id: d.id,
        vpa: d.vpa,
        name: 'Ravi',
        amountPaise: d.amountPaise,
        kind: TxKind.lent,
        source: TxSource.upiId,
        startedAt: s.now,
        personId: ravi.id,
      ),
      success: true,
    );
    expect(s.person(ravi.id)!.vpa, 'ravi@okaxis');
    expect(s.personByVpa('RAVI@okaxis')?.id, ravi.id);
    // The same UPI ID moved to another person leaves the first one.
    final ravi2 = await s.addPerson('Ravi K');
    await s.linkVpa(ravi2.id, 'ravi@okaxis');
    expect(s.person(ravi.id)!.vpa, isNull);
    expect(s.personByVpa('ravi@okaxis')?.id, ravi2.id);
  });

  test('contact pick matches by UPI ID, phone, then name', () async {
    final s = await fresh();
    final a = await s.personFromContact('Faraz', phone: '+91 98765 43210');
    final b = await s.personFromContact(
      'Faraz Ahmed',
      phone: '09876543210',
      vpa: 'faraz@ybl',
    );
    expect(b.id, a.id);
    expect(s.person(a.id)!.vpa, 'faraz@ybl');
    final c = await s.personFromContact('F', vpa: 'faraz@ybl');
    expect(c.id, a.id);
    expect(s.people.length, 1);
  });

  test('existing investments add to holdings, not to the balance', () async {
    final s = await fresh();
    await s.setHoldingBefore('sip', 2500000);
    await s.recordPayment(
      draft(s, 500000, kind: TxKind.investment, sub: 'sip'),
      success: true,
    );
    expect(s.holdings['sip'], 3000000);
    expect(s.investedTotal, 3000000);
    expect(s.balance, 1845000 - 500000);
    await s.setHoldingBefore('sip', null);
    expect(s.holdings['sip'], 500000);
  });

  test('Correct: a payment made outside the app can be money lent', () async {
    final s = await fresh();
    final p = await s.addPerson('Faraz');
    await s.correctBalance(
      1845000 - 200000,
      CorrectMode.spent,
      spentAs: TxKind.lent,
      personId: p.id,
    );
    expect(s.balance, 1845000 - 200000);
    expect(s.owed[p.id], 200000);
    expect(s.budgetLeft, 1000000);
  });

  test(
    'upgrade from the first version keeps people and adds UPI IDs',
    () async {
      sqfliteFfiInit();
      final path = '${Directory.systemTemp.createTempSync('pz').path}/u.db';
      var db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) async {
            await db.execute(
              'CREATE TABLE people(id TEXT PRIMARY KEY, name TEXT NOT NULL)',
            );
            await db.insert('people', {'id': 'p1', 'name': 'Ravi'});
          },
        ),
      );
      await db.close();
      db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(version: 2, onUpgrade: upgradeSchema),
      );
      await db.update('people', {'vpa': 'ravi@okaxis'});
      final rows = await db.query('people');
      expect(rows.single['name'], 'Ravi');
      expect(rows.single['vpa'], 'ravi@okaxis');
      await db.close();
    },
  );

  test(
    'an outside payment entered on Correct is not added again by its late SMS',
    () async {
      final s = await fresh();
      final p = await s.addPerson('Faraz');
      await s.correctBalance(
        1845000 - 200000,
        CorrectMode.spent,
        spentAs: TxKind.lent,
        personId: p.id,
      );
      final added = await s.applySms([
        BankSms(
          direction: SmsDirection.debit,
          amountPaise: 200000,
          at: clock.add(const Duration(minutes: 30)),
          sender: 'VM-HDFCBK',
          accountTail: '1234',
        ),
      ]);
      expect(added, 0);
      expect(s.balance, 1845000 - 200000);
      expect(s.txns.length, 1);
    },
  );

  test(
    'people from before UPI IDs were stored get theirs back on start',
    () async {
      final s = await fresh();
      final salna = await s.addPerson('Salna');
      // An old blocked payment: recorded as failed, before vpa existed.
      await s.recordPayment(
        PayDraft(
          id: newId(),
          vpa: 'salna@okaxis',
          name: 'Salna',
          amountPaise: 50000,
          kind: TxKind.lent,
          source: TxSource.upiId,
          startedAt: s.now,
          personId: salna.id,
        ),
        success: false,
      );
      salna.vpa = null;
      await s.repo.putPerson(salna);
      final again = AppState(s.repo, clock: () => clock);
      await again.load();
      expect(again.person(salna.id)!.vpa, 'salna@okaxis');
      expect(again.personByVpa('salna@okaxis')?.name, 'Salna');
    },
  );

  test(
    'money owed from before Pause counts, without touching the balance',
    () async {
      final s = await fresh();
      final p = await s.addPerson('Client');
      await s.setOwedBefore(p.id, 1500000);
      expect(s.owed[p.id], 1500000);
      expect(s.owedTotal, 1500000);
      expect(s.balance, 1845000);
      await s.addMoney(500000, repaidBy: p.id);
      expect(s.owed[p.id], 1000000);
      expect(s.balance, 1845000 + 500000);
      await s.setOwedBefore(p.id, null);
      expect(s.owed.containsKey(p.id), isFalse);
    },
  );

  test('I owe: borrowed, earlier debts and repaying through Pay', () async {
    final s = await fresh();
    final p = await s.addPerson('Uncle');
    await s.setOweBefore(p.id, 2000000);
    await s.addMoney(1000000, borrowedFrom: p.id);
    expect(s.balance, 1845000 + 1000000);
    expect(s.owing[p.id], 3000000);
    expect(s.owed, isEmpty);
    await s.recordPayment(
      PayDraft(
        id: newId(),
        vpa: 'uncle@okaxis',
        name: 'Uncle',
        amountPaise: 500000,
        kind: TxKind.repaid,
        source: TxSource.upiId,
        startedAt: s.now,
        personId: p.id,
      ),
      success: true,
    );
    expect(s.owing[p.id], 2500000);
    expect(s.owingTotal, 2500000);
    expect(s.balance, 1845000 + 1000000 - 500000);
    expect(s.budgetLeft, 1000000); // repaying isn't spending
    expect(s.person(p.id)!.vpa, 'uncle@okaxis');
  });

  test('Correct: cash withdrawn counts as spent, category Cash', () async {
    final s = await fresh();
    await s.correctBalance(1845000 - 200000, CorrectMode.cash);
    expect(s.balance, 1845000 - 200000);
    expect(s.txns.first.kind, TxKind.expense);
    expect(s.txns.first.categoryId, 'cash');
    expect(s.category('cash')?.name, 'Cash');
    expect(s.budgetLeft, 1000000 - 200000);
  });

  test('Edit payment: a new amount moves the balance and spending', () async {
    final s = await fresh();
    await s.recordPayment(draft(s, 65000), success: true);
    final b = s.balance;
    final spent = s.spentThisMonth;
    final tx = s.txns.first;
    await s.updatePayment(tx, amountPaise: 50000);
    expect(tx.amountPaise, 50000);
    expect(s.balance, b + 15000);
    expect(s.spentThisMonth, spent - 15000);
    await s.updatePayment(tx, amountPaise: 80000);
    expect(s.balance, b - 15000);
    expect(s.spentThisMonth, spent + 15000);
  });

  test('Accounts: the chosen one is the balance payments come from', () async {
    final s = await fresh();
    final main = s.accountId;
    final mainBal = s.balance;
    final nre = await s.addAccount('Federal', 'NRE', 5000000);
    expect(s.accounts.length, 2);
    expect(s.accountsTotal, mainBal + 5000000);
    await s.chooseAccount(nre.id);
    expect(s.balance, 5000000);
    expect(s.account.name, 'Federal');
    await s.recordPayment(draft(s, 100000), success: true);
    expect(s.balance, 4900000);
    expect(s.txns.first.accountId, nre.id);
    expect(s.balanceOf(main), mainBal); // untouched
    expect(s.canRemoveAccount(nre.id), isFalse);
    await s.chooseAccount(main);
    expect(s.balance, mainBal);
    expect(s.balanceOf(nre.id), 4900000);
    expect(s.canRemoveAccount(nre.id), isFalse); // has a payment
    final spare = await s.addAccount('SBI', 'Savings', 0);
    await s.removeAccount(spare);
    expect(s.accounts.length, 2);
  });
}
