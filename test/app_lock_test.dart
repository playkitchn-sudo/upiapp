import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:upispendtracker/data/db.dart';
import 'package:upispendtracker/main.dart';
import 'package:upispendtracker/state/app_state.dart';

void main() {
  testWidgets('App lock: locked start shows the coin, unlock opens Home', (
    t,
  ) async {
    var allow = false;
    var asked = 0;
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('upi_spend_tracker/lock'),
      (c) async {
        if (c.method == 'available') return true;
        asked++;
        return allow;
      },
    );
    await t.binding.setSurfaceSize(const Size(400, 900));
    final s = (await t.runAsync(() async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        '${Directory.systemTemp.createTempSync('pzl').path}/t.db',
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) => createSchema(db),
        ),
      );
      final s = AppState(Repo(db));
      await s.load();
      await s.completeSetup(
        name: 'A',
        balancePaise: 100000,
        budgetPaise: null,
        sms: false,
        fixedItems: [],
      );
      await s.setAppLock(true);
      return s;
    }))!;
    await t.pumpWidget(PauseApp(state: s));
    await t.pump();
    await t.pump();
    expect(find.byKey(const ValueKey('lock-coin')), findsOneWidget);
    expect(find.text('My accounts'), findsNothing);
    expect(asked, 1);

    allow = true;
    await t.tap(find.byKey(const ValueKey('lock-coin')));
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('lock-coin')), findsNothing);
    expect(find.text('My accounts'), findsOneWidget);
  });
}
