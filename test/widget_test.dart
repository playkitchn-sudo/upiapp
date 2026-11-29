import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:upispendtracker/data/db.dart';
import 'package:upispendtracker/data/models.dart';
import 'package:upispendtracker/main.dart';
import 'package:upispendtracker/state/app_state.dart';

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
      final s = (await t.runAsync(blank))!;
      await t.pumpWidget(PauseApp(state: s));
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
      'Pay UPI ID',
    ]) {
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
            (c) async => picked,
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
      await t.tap(find.text('Pay UPI ID').first);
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
}
