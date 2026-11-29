import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:upispendtracker/data/db.dart';
import 'package:upispendtracker/main.dart';
import 'package:upispendtracker/state/app_state.dart';

Future<void> settle(WidgetTester t, [int n = 6]) async {
  for (var i = 0; i < n; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await t.pump(const Duration(milliseconds: 400));
  }
}

Finder hint(String h) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.hintText == h,
);

void main() {
  final launched = <String>[];
  final packages = <String?>[];
  setUp(() {
    launched.clear();
    packages.clear();
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    m.setMockMethodCallHandler(
      const MethodChannel('upi_spend_tracker/sms'),
      (c) async => false,
    );
    m.setMockMethodCallHandler(
      const MethodChannel('upi_spend_tracker/contacts'),
      (c) async => null,
    );
    m.setMockMethodCallHandler(const MethodChannel('upi_spend_tracker/upi'), (
      c,
    ) async {
      if (c.method == 'installedUpiApps') {
        return [
          {'package': 'com.phonepe.app', 'name': 'PhonePe'},
          {'package': 'in.org.npci.upiapp', 'name': 'BHIM'},
        ];
      }
      launched.add((c.arguments as Map)['uri'] as String);
      packages.add((c.arguments as Map)['package'] as String?);
      return {
        'resultCode': -1,
        'hasData': true,
        'extras': {'response': 'Status=SUCCESS&txnId=T${launched.length}'},
      };
    });
  });

  testWidgets('Pay UPI ID to two lent people in a row', (t) async {
    await t.binding.setSurfaceSize(const Size(400, 900));
    final s = (await t.runAsync(() async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        '${Directory.systemTemp.createTempSync('pzp').path}/t.db',
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) => createSchema(db),
        ),
      );
      final s = AppState(Repo(db));
      await s.load();
      await s.completeSetup(
        name: 'A',
        balancePaise: 1000000,
        budgetPaise: null,
        sms: false,
        fixedItems: [],
      );
      return s;
    }))!;
    await t.pumpWidget(PauseApp(state: s));
    await settle(t);

    for (final (vpa, who) in [('ravi@ybl', 'Ravi'), ('sita@okaxis', 'Sita')]) {
      await t.tap(find.text('Pay UPI ID').first);
      await settle(t);
      final fields = find.byType(TextField);
      await t.enterText(fields.first, vpa);
      await t.pump();
      await t.tap(find.text('Lent'));
      await settle(t);
      final add = find.text('New person');
      await t.tap(
        add.evaluate().isNotEmpty ? add.last : find.text('Add / Edit').last,
      );
      await settle(t);
      await t.enterText(hint('New person'), who);
      await t.pump();
      // amount field: the one with the number keyboard
      final amt = find.byWidgetPredicate(
        (w) => w is TextField && w.textAlign == TextAlign.right,
      );
      if (who == 'Ravi') {
        await t.tap(find.text('Done'));
        await settle(t);
      } else {
        // Second person: go straight to the amount without tapping Done.
        await t.tap(amt);
        await settle(t);
      }
      await t.enterText(amt, '100');
      await settle(t);
      final btn = find.ancestor(
        of: find.text('Pay '),
        matching: find.byWidgetPredicate(
          (w) => w.runtimeType.toString() == 'PzPrimaryButton',
        ),
      );
      expect(btn, findsOneWidget);
      // ignore: avoid_dynamic_calls
      expect((t.widget(btn) as dynamic).onPressed, isNotNull, reason: who);
      await t.tap(find.text('Pay '));
      for (var i = 0; i < 20; i++) {
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await t.pump(const Duration(milliseconds: 300));
      }
      await settle(t);
    }
    expect(launched.length, 2);
    expect(s.people.length, 2);
    // Amount is typed in the UPI app, not sent in the link.
    expect(
      launched.every((u) => !u.contains('am=')),
      isTrue,
      reason: '$launched',
    );
    expect(packages, everyElement('in.org.npci.upiapp')); // BHIM by default
    expect(s.txns.where((x) => x.amountPaise == 10000).length, 2);

    // Profile: choose PhonePe; the next payment opens it.
    await t.tap(find.byKey(const ValueKey('profile')));
    await settle(t);
    expect(find.text('BHIM'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('upi-com.phonepe.app')));
    await settle(t);
    expect(s.upiApp, 'com.phonepe.app');
  });
}
