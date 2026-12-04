import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:upispendtracker/backup/backup.dart';
import 'package:upispendtracker/backup/backup_password.dart';
import 'package:upispendtracker/data/db.dart';
import 'package:upispendtracker/main.dart';
import 'package:upispendtracker/state/app_state.dart';

Future<AppState> _state(WidgetTester t, {bool setup = true}) async =>
    (await t.runAsync(() async {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        '${Directory.systemTemp.createTempSync('pzb').path}/t.db',
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, _) => createSchema(db),
        ),
      );
      final s = AppState(Repo(db));
      await s.load();
      if (setup) {
        await s.completeSetup(
          name: 'Afsal',
          balancePaise: 1845000,
          budgetPaise: null,
          sms: false,
          fixedItems: [],
        );
      }
      return s;
    }))!;

/// Lets real async work (Argon2, the database) finish between frames.
Future<void> _settle(WidgetTester t, [int n = 12]) async {
  for (var i = 0; i < n; i++) {
    await t.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await t.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  test('backup password rules', () {
    expect(BackupPassword.strong('short1'), isFalse);
    expect(BackupPassword.strong('password'), isFalse);
    expect(BackupPassword.strong('12345678'), isFalse);
    expect(BackupPassword.strong('87654321'), isFalse);
    expect(BackupPassword.strong('aaaaaaaa'), isFalse);
    expect(BackupPassword.strong('qwertyui'), isFalse);
    expect(BackupPassword.strong('Kerala@Rain7'), isTrue);
    expect(BackupPassword.strong('tea stall 42'), isTrue);
  });

  testWidgets('Backup from Profile, then restore on a fresh install', (
    t,
  ) async {
    final store = MemoryPasswordStore();
    BackupPassword.store = store;
    Uint8List? saved;
    String? savedName;
    Backup.save = (name, bytes) async {
      savedName = name;
      saved = bytes;
      return true;
    };
    for (final ch in ['upi_spend_tracker/upi', 'upi_spend_tracker/lock']) {
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        MethodChannel(ch),
        (c) async => c.method == 'installedUpiApps' ? <Object>[] : false,
      );
    }
    await t.binding.setSurfaceSize(const Size(400, 900));

    // Backup: set a password the first time.
    final s = await _state(t);
    await t.pumpWidget(PauseApp(state: s));
    await _settle(t, 4);
    await t.tap(find.byKey(const ValueKey('profile')));
    await _settle(t, 4);
    await t.tap(find.byKey(const ValueKey('backup')));
    await _settle(t, 3);
    await t.enterText(find.byKey(const ValueKey('backup-pw')), 'password');
    await t.enterText(
      find.byKey(const ValueKey('backup-pw-again')),
      'password',
    );
    await t.tap(find.text('Save backup'));
    await _settle(t, 3);
    expect(saved, isNull, reason: 'a common password is refused');
    await t.enterText(find.byKey(const ValueKey('backup-pw')), 'Kerala@Rain7');
    await t.enterText(
      find.byKey(const ValueKey('backup-pw-again')),
      'Kerala@Rain7',
    );
    await t.tap(find.text('Save backup'));
    await _settle(t);
    expect(saved, isNotNull);
    expect(savedName, startsWith('pause-backup-'));
    expect(savedName, endsWith('.pause'));
    expect(store.pw, 'Kerala@Rain7');
    expect(s.lastBackup, isNotNull);

    // A second backup doesn't ask again.
    saved = null;
    await t.tap(find.byKey(const ValueKey('backup')));
    await _settle(t);
    expect(saved, isNotNull);
    expect(find.byKey(const ValueKey('backup-pw')), findsNothing);

    // Fresh install: Restore backup, wrong password first.
    store.pw = null;
    final bytes = saved!;
    Backup.pickBytes = () async => bytes;
    final fresh = await _state(t, setup: false);
    await t.pumpWidget(const SizedBox());
    await t.pumpWidget(PauseApp(key: UniqueKey(), state: fresh));
    await _settle(t, 3);
    expect(find.byKey(const ValueKey('start-fresh')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('start-restore')));
    await _settle(t, 3);
    await t.enterText(find.byKey(const ValueKey('backup-pw')), 'wrong pass');
    await t.tap(find.text('Restore'));
    await _settle(t);
    expect(find.byKey(const ValueKey('backup-pw')), findsOneWidget);
    expect(fresh.setupDone, isFalse);
    await t.enterText(find.byKey(const ValueKey('backup-pw')), 'Kerala@Rain7');
    await t.tap(find.text('Restore'));
    await _settle(t);
    expect(fresh.setupDone, isTrue);
    expect(fresh.name, 'Afsal');
    expect(fresh.balance, 1845000);
    expect(store.pw, 'Kerala@Rain7');
    expect(find.text('My accounts'), findsOneWidget);
  });
}
