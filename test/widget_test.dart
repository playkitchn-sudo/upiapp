import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:upispendtracker/data/db.dart';
import 'package:upispendtracker/data/models.dart';
import 'package:upispendtracker/main.dart';
import 'package:upispendtracker/sms/bank_sms_parser.dart';
import 'package:upispendtracker/state/app_state.dart';
import 'package:upispendtracker/ui/widgets/common.dart';

Future<AppState> blank() async {
  sqfliteFfiInit();
  final db = await databaseFactoryFfi.openDatabase(
    '${Directory.systemTemp.createTempSync('pzw').path}/t.db',
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) => createSchema(db),
    ),
  );
  final s = AppState(Repo(db));
  await s.load();
  return s;
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await t.pump(const Duration(milliseconds: 400));
  }
}

void main() {
  setUp(() {
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final ch in ['upi_spend_tracker/sms', 'upi_spend_tracker/upi']) {
      m.setMockMethodCallHandler(
        MethodChannel(ch),
        (c) async => c.method == 'installedUpiApps' ? [] : false,
      );
    }
  });

  testWidgets(
    'first-time setup leads to Home, then History and Insights open',
    (t) async {
      await t.binding.setSurfaceSize(const Size(400, 860));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('upi_spend_tracker/upi'),
            (c) async {
              if (c.method == 'installedUpiApps') {
                return [
                  {'package': 'com.phonepe.app', 'name': 'PhonePe'},
                  {'package': 'in.org.npci.upiapp', 'name': 'BHIM'},
                ];
              }
              return null;
            },
          );
      final s = (await t.runAsync(blank))!;
      await t.pumpWidget(PauseApp(state: s));
      await settle(t);

      await t.tap(find.text('Start fresh'));
      await settle(t);
      await t.enterText(find.byType(TextField), 'Afsal');
      await t.pump();
      expect(find.text('Hi, Afsal'), findsOneWidget);
      await t.tap(find.text('Continue'));
      await settle(t);

      await t.enterText(find.byType(TextField), '18450');
      await t.pump();
      await t.tap(find.text('Next'));
      await settle(t);
      await t.enterText(find.byType(TextField), '10000');
      await t.pump();
      await t.tap(find.text('Next'));
      await settle(t);
      // Choose the UPI app payments open in.
      await t.tap(find.byKey(const ValueKey('upi-in.org.npci.upiapp')));
      await t.pump();
      await t.tap(find.text('Next'));
      await settle(t);
      await t.tap(find.text('Start'));
      // Database writes are real I/O; give slow CI machines time.
      for (var i = 0; i < 100 && !s.setupDone; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();
      }
      await settle(t);

      expect(s.setupDone, isTrue);
      expect(s.upiApp, 'in.org.npci.upiapp');
      expect(s.balance, 1845000);
      expect(s.budget, 1000000);
      expect(find.byKey(const ValueKey('centre')), findsOneWidget);

      await t.tap(find.byKey(const ValueKey('tab-history')));
      await settle(t);
      expect(find.byType(TextField), findsOneWidget); // search

      await t.tap(find.byKey(const ValueKey('tab-insights')));
      await settle(t);
      await t.tap(find.byKey(const ValueKey('centre')));
      await settle(t);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('every Home screen opens with data in it', (t) async {
    await t.binding.setSurfaceSize(const Size(400, 860));
    final s = (await t.runAsync(() async {
      final s = await blank();
      await s.completeSetup(
        name: 'Afsal',
        balancePaise: 1845000,
        budgetPaise: 1000000,
        sms: false,
        fixedItems: [
          FixedItem(
            id: newId(),
            name: 'Rent',
            amountPaise: 900000,
            day: 5,
            startMonth: s.monthIndex,
            months: 12,
          ),
        ],
      );
      final friend = await s.addPerson('Ravi');
      for (final (kind, cat, person) in [
        (TxKind.expense, 'food', null),
        (TxKind.investment, 'sip', null),
        (TxKind.lent, null, friend.id),
      ]) {
        await s.recordPayment(
          PayDraft(
            id: newId(),
            vpa: 'x@oksbi',
            name: 'Someone',
            amountPaise: 25000,
            kind: kind,
            source: TxSource.upiId,
            startedAt: s.now,
            categoryId: cat,
            personId: person,
          ),
          success: true,
        );
      }
      return s;
    }))!;
    await t.pumpWidget(PauseApp(state: s));
    await settle(t);

    for (final label in [
      'Invested',
      'Owes me',
      'Fixed this month',
      'Add money',
      'Correct',
      'To people',
    ]) {
      // Home scrolls; bring the row clear of the bottom bar first.
      await t.ensureVisible(find.text(label).first);
      await settle(t);
      await t.tap(find.text(label).first);
      await settle(t);
      await t.pageBack();
      await settle(t);
    }
    await t.tap(find.byKey(const ValueKey('tab-history')));
    await settle(t);
    expect(find.text('Someone'), findsWidgets);
    await t.tap(find.byKey(const ValueKey('tab-insights')));
    await settle(t);
    expect(t.takeException(), isNull);
  });

  for (final picked in [null, 'Ravi Kumar']) {
    testWidgets('Lent: add a person (contact picker returns $picked)', (
      t,
    ) async {
      await t.binding.setSurfaceSize(const Size(400, 860));
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('upi_spend_tracker/contacts'),
            (c) async => picked == null ? null : {'name': picked},
          );
      final s = (await t.runAsync(() async {
        final s = await blank();
        await s.completeSetup(
          name: 'A',
          balancePaise: 100000,
          budgetPaise: null,
          sms: false,
          fixedItems: [],
        );
        return s;
      }))!;
      await t.pumpWidget(PauseApp(state: s));
      await settle(t);
      await t.tap(find.text('To people').first);
      await settle(t);
      await t.tap(find.text('Lent'));
      await settle(t);
      await t.tap(find.text('New person'));
      await settle(t);
      if (picked == null) {
        final field = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == 'New person',
        );
        expect(field, findsOneWidget);
        await t.enterText(field, 'Ravi');
        await t.pump();
        await t.tap(find.text('Done'));
        await settle(t);
      }
      for (var i = 0; i < 40 && s.people.isEmpty; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump();
      }
      await settle(t);
      expect(s.people.single.name, picked ?? 'Ravi');
      expect(find.text(picked ?? 'Ravi'), findsWidgets);
      expect(t.takeException(), isNull);
    });
  }

  Future<AppState> ready(WidgetTester t) async {
    await t.binding.setSurfaceSize(const Size(400, 860));
    return (await t.runAsync(() async {
      final s = await blank();
      await s.completeSetup(
        name: 'A',
        balancePaise: 1845000,
        budgetPaise: null,
        sms: false,
        fixedItems: [],
      );
      return s;
    }))!;
  }

  Future<void> waitFor(WidgetTester t, bool Function() done) async {
    for (var i = 0; i < 40 && !done(); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await t.pump();
    }
    await settle(t);
  }

  testWidgets('eye button hides and shows the balance', (t) async {
    final s = await ready(t);
    await t.pumpWidget(PauseApp(state: s));
    await settle(t);
    expect(find.text('₹18,450'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('hide-balance')));
    // The setting flips before the database write and rebuild finish, so
    // wait for the screen itself (slow CI machines).
    await waitFor(t, () => find.text('₹ ******').evaluate().isNotEmpty);
    expect(find.text('₹18,450'), findsNothing);
    // Balance, month spending, Invested, Owes me and I owe all hide.
    expect(find.text('₹ ******'), findsNWidgets(5));
    await t.tap(find.byKey(const ValueKey('hide-balance')));
    await waitFor(t, () => find.text('₹18,450').evaluate().isNotEmpty);
    expect(s.hideBalance, isFalse);
    expect(find.text('₹18,450'), findsOneWidget);
  });

  testWidgets('a higher bank SMS balance shows a gold dot and a card', (
    t,
  ) async {
    final s = await ready(t);
    final higher = s.balance + 500000;
    await t.runAsync(
      () => s.applySms([
        BankSms(
          direction: SmsDirection.credit,
          amountPaise: 500000,
          at: s.now.add(const Duration(minutes: 1)),
          sender: 'VM-HDFCBK',
          accountTail: '1234',
          balancePaise: higher,
        ),
      ]),
    );
    expect(s.smsCheck, higher);
    await t.pumpWidget(PauseApp(state: s));
    await settle(t);
    expect(find.byKey(const ValueKey('sms-check')), findsOneWidget);
    expect(find.byType(PzDot), findsNWidgets(2)); // header + card
    await t.tap(find.byKey(const ValueKey('sms-check')));
    await settle(t);
    expect(find.text('Amount'), findsWidgets);
    await t.pageBack();
    await settle(t);
    // Checked: the card and the dot are gone.
    expect(s.smsCheck, isNull);
    expect(find.byKey(const ValueKey('sms-check')), findsNothing);
    expect(find.byType(PzDot), findsNothing);
  });

  testWidgets('My accounts: add one, choose it, header shows it', (t) async {
    final s = await ready(t);
    await t.pumpWidget(PauseApp(state: s));
    await settle(t);
    await t.tap(find.text('My accounts'));
    await settle(t);
    await t.tap(find.text('Add / Edit'));
    await settle(t);
    final card = find.byKey(const ValueKey('account-add'));
    Finder field(String hint) => find.descendant(
      of: card,
      matching: find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == hint,
      ),
    );
    await t.enterText(field('Bank name'), 'Federal');
    await t.tap(find.descendant(of: card, matching: find.text('NRE')));
    await t.enterText(field('Balance'), '50000');
    await t.pump();
    await t.tap(find.descendant(of: card, matching: find.text('Add')));
    await waitFor(t, () => s.accounts.length == 2);
    await waitFor(t, () => card.evaluate().isEmpty);
    final nre = s.accounts.last;
    expect(nre.type, 'NRE');
    await t.tap(find.byKey(ValueKey('account-${nre.id}')));
    await waitFor(t, () => s.accountId == nre.id);
    expect(s.balance, 5000000);
    expect(find.text('Federal · NRE'), findsOneWidget);
  });

  testWidgets('Fixed: one tap on Add saves the new item', (t) async {
    final s = await ready(t);
    await t.pumpWidget(PauseApp(state: s));
    await settle(t);
    await t.tap(find.text('Fixed this month').first);
    await settle(t);
    await t.tap(find.text('Add / Edit'));
    await settle(t);
    final card = find.byKey(const ValueKey('fixed-add'));
    expect(card, findsOneWidget);
    Finder field(String hint) => find.descendant(
      of: card,
      matching: find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == hint,
      ),
    );
    await t.enterText(field('Name'), 'Rent');
    await t.enterText(field('Amount'), '9000');
    await t.enterText(field('Day'), '5');
    await t.pump();
    await t.tap(find.descendant(of: card, matching: find.text('Add')));
    await waitFor(t, () => s.fixed.isNotEmpty);
    expect(s.fixed.single.name, 'Rent');
    // The form closes after the save lands, which is slow on CI machines.
    await waitFor(t, () => card.evaluate().isEmpty);
    expect(card, findsNothing);
    expect(find.text('Rent'), findsOneWidget);
  });

  testWidgets('Pay: choosing a person fills their UPI ID', (t) async {
    final s = await ready(t);
    await t.runAsync(() async {
      final p = await s.addPerson('Faraz');
      await s.linkVpa(p.id, 'faraz@ybl');
    });
    await t.pumpWidget(PauseApp(state: s));
    await settle(t);
    await t.tap(find.text('To people').first);
    await settle(t);
    await t.tap(find.text('Lent'));
    await settle(t);
    await t.tap(find.text('Faraz').first);
    await settle(t);
    expect(
      find.byWidgetPredicate(
        (w) => w is TextField && w.controller?.text == 'faraz@ybl',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Pay: typing a known UPI ID picks the person', (t) async {
    final s = await ready(t);
    await t.runAsync(() async {
      final p = await s.addPerson('Faraz');
      await s.linkVpa(p.id, 'faraz@ybl');
    });
    await t.pumpWidget(PauseApp(state: s));
    await settle(t);
    await t.tap(find.text('To people').first);
    await settle(t);
    await t.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == 'UPI ID',
      ),
      'faraz@ybl',
    );
    await settle(t);
    expect(find.text('Faraz'), findsWidgets);
    expect(find.text('Person'), findsOneWidget);
  });

  testWidgets('Owes me: enter what someone owed from before', (t) async {
    final s = await ready(t);
    await t.runAsync(() => s.addPerson('Client'));
    await t.pumpWidget(PauseApp(state: s));
    await settle(t);
    await t.tap(find.text('Owes me').first);
    await settle(t);
    await t.tap(find.text('Add / Edit'));
    await settle(t);
    final p = s.people.single;
    await t.enterText(
      find.descendant(
        of: find.byKey(ValueKey('owed-${p.id}')),
        matching: find.byType(TextField),
      ),
      '15000',
    );
    await waitFor(t, () => s.owedTotal > 0);
    expect(s.owedBefore(p.id), 1500000);
    await t.tap(find.text('Done'));
    await settle(t);
    expect(find.text('Client'), findsOneWidget);
    expect(find.text('₹15,000'), findsWidgets);
    expect(s.balance, 1845000);
  });

  testWidgets('I owe opens from Home and Pay has Repay', (t) async {
    final s = await ready(t);
    await t.runAsync(() async {
      final p = await s.addPerson('Uncle');
      await s.setOweBefore(p.id, 500000);
    });
    await t.pumpWidget(PauseApp(state: s));
    await settle(t);
    expect(find.text('I owe'), findsOneWidget);
    await t.tap(find.text('I owe'));
    await settle(t);
    expect(find.text('Uncle'), findsOneWidget);
    await t.pageBack();
    await settle(t);
    await t.tap(find.text('To people').first);
    await settle(t);
    await t.tap(find.text('Repay'));
    await settle(t);
    expect(find.text('Uncle'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Pay: a UPI ID typed for a chosen person is saved to them', (
    t,
  ) async {
    final s = await ready(t);
    await t.runAsync(() async {
      final a = await s.addPerson('Faraz');
      await s.linkVpa(a.id, 'faraz@ybl');
      await s.addPerson('Vahid');
    });
    await t.pumpWidget(PauseApp(state: s));
    await settle(t);
    await t.tap(find.text('To people').first);
    await settle(t);
    await t.tap(find.text('Lent'));
    await settle(t);
    await t.tap(find.text('Faraz').first);
    await settle(t);
    final vpaField = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'UPI ID',
    );
    expect(t.widget<TextField>(vpaField).controller!.text, 'faraz@ybl');
    // Vahid has none: the field empties and waits for it.
    await t.tap(find.text('Vahid').first);
    await settle(t);
    expect(t.widget<TextField>(vpaField).controller!.text, '');
    expect(t.widget<TextField>(vpaField).focusNode!.hasFocus, isTrue);
    await t.enterText(vpaField, 'vahid@okaxis');
    await waitFor(t, () => s.people.any((p) => p.vpa == 'vahid@okaxis'));
    expect(s.people.firstWhere((p) => p.name == 'Vahid').vpa, 'vahid@okaxis');
    expect(s.people.firstWhere((p) => p.name == 'Faraz').vpa, 'faraz@ybl');
  });

  testWidgets('Correct: type the amount spent; categories show at once', (
    t,
  ) async {
    final s = await ready(t);
    await t.pumpWidget(PauseApp(state: s));
    await settle(t);
    await t.tap(find.text('Correct').first);
    await settle(t);
    expect(find.text('Category'), findsOneWidget);
    await t.enterText(
      find.byWidgetPredicate(
        (w) => w is TextField && w.decoration?.hintText == '0',
      ),
      '450',
    );
    await settle(t);
    await t.tap(find.text('Update to ₹18,000'));
    await waitFor(t, () => s.balance == 1800000);
    expect(s.balance, 1800000);
    expect(s.txns.first.amountPaise, 45000);
  });
}
