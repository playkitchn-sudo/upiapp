import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_sqlcipher/sqflite.dart';

import 'models.dart';

const _dbName = 'pause.db';
const _keyName = 'pause_db_key_v1';
const _schemaVersion = 2;

/// Opens the app database, encrypted with SQLCipher. The 256-bit key is made
/// once on the phone and kept in Android Keystore-backed storage, so the
/// database file is unreadable off the device or by other apps.
Future<Database> openEncryptedDb() async {
  const storage = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );
  var key = await storage.read(key: _keyName);
  if (key == null) {
    final rnd = Random.secure();
    key = base64Url.encode(List<int>.generate(32, (_) => rnd.nextInt(256)));
    await storage.write(key: _keyName, value: key);
  }
  final path = p.join(await getDatabasesPath(), _dbName);
  return openDatabase(
    path,
    password: key,
    version: _schemaVersion,
    onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
    onCreate: (db, _) => createSchema(db),
    onUpgrade: upgradeSchema,
  );
}

Future<void> createSchema(DatabaseExecutor db) async {
  await db.execute('''
    CREATE TABLE accounts(
      id TEXT PRIMARY KEY, name TEXT NOT NULL, tail TEXT)''');
  await db.execute('''
    CREATE TABLE txns(
      id TEXT PRIMARY KEY,
      account_id TEXT NOT NULL REFERENCES accounts(id),
      at INTEGER NOT NULL,
      amount INTEGER NOT NULL CHECK(amount > 0),
      kind TEXT NOT NULL,
      status TEXT NOT NULL,
      source TEXT NOT NULL,
      category_id TEXT, sub TEXT, person_id TEXT,
      payee_vpa TEXT, payee_name TEXT, note TEXT,
      upi_ref TEXT, upi_txn_id TEXT, raw_response TEXT,
      fixed_id TEXT, in_source TEXT)''');
  await db.execute('CREATE INDEX txns_at ON txns(at)');
  await db.execute(
    '''
    CREATE TABLE categories(
      id TEXT PRIMARY KEY, grp TEXT NOT NULL, name TEXT NOT NULL,
      short TEXT, icon TEXT NOT NULL, ord INTEGER NOT NULL, hidden INTEGER NOT NULL)''',
  );
  await db.execute(
    'CREATE TABLE people(id TEXT PRIMARY KEY, name TEXT NOT NULL, vpa TEXT, phone TEXT)',
  );
  await db.execute('''
    CREATE TABLE payees(
      vpa TEXT PRIMARY KEY, name TEXT NOT NULL, kind TEXT NOT NULL,
      category_id TEXT, sub TEXT, person_id TEXT)''');
  await db.execute('''
    CREATE TABLE fixed(
      id TEXT PRIMARY KEY, name TEXT NOT NULL, amount INTEGER NOT NULL,
      day INTEGER NOT NULL, start_month INTEGER NOT NULL, months INTEGER,
      payee_vpa TEXT)''');
  await db.execute('CREATE TABLE settings(k TEXT PRIMARY KEY, v TEXT)');
  for (final c in kDefaultCategories) {
    await db.insert('categories', c.toRow());
  }
}

/// Keeps the user's data when an update changes the tables.
Future<void> upgradeSchema(Database db, int from, int to) async {
  if (from < 2) {
    await db.execute('ALTER TABLE people ADD COLUMN vpa TEXT');
    await db.execute('ALTER TABLE people ADD COLUMN phone TEXT');
  }
}

/// Everything read at start. Personal-scale data, so it lives in memory and
/// every change is written straight through.
class Snapshot {
  Snapshot({
    required this.accounts,
    required this.txns,
    required this.categories,
    required this.people,
    required this.payees,
    required this.fixed,
    required this.settings,
  });
  final List<Map<String, Object?>> accounts;
  final List<Txn> txns;
  final List<Category> categories;
  final List<Person> people;
  final List<Payee> payees;
  final List<FixedItem> fixed;
  final Map<String, String> settings;
}

class Repo {
  Repo(this.db);
  final Database db;

  Future<Snapshot> load() async {
    final s = await db.query('settings');
    return Snapshot(
      accounts: await db.query('accounts'),
      txns: (await db.query(
        'txns',
        orderBy: 'at DESC',
      )).map(Txn.fromRow).toList(),
      categories: (await db.query(
        'categories',
        orderBy: 'ord',
      )).map(Category.fromRow).toList(),
      people: (await db.query('people')).map(Person.fromRow).toList(),
      payees: (await db.query('payees')).map(Payee.fromRow).toList(),
      fixed: (await db.query('fixed')).map(FixedItem.fromRow).toList(),
      settings: {
        for (final r in s) r['k'] as String: (r['v'] as String?) ?? '',
      },
    );
  }

  Future<void> putTxn(Txn t) => db.insert(
    'txns',
    t.toRow(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
  Future<void> deleteTxn(String id) =>
      db.delete('txns', where: 'id = ?', whereArgs: [id]);
  Future<void> putCategory(Category c) => db.insert(
    'categories',
    c.toRow(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
  Future<void> putPerson(Person x) => db.insert(
    'people',
    x.toRow(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
  Future<void> putPayee(Payee x) => db.insert(
    'payees',
    x.toRow(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
  Future<void> putFixed(FixedItem f) => db.insert(
    'fixed',
    f.toRow(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
  Future<void> deleteFixed(String id) =>
      db.delete('fixed', where: 'id = ?', whereArgs: [id]);
  Future<void> putAccount(String id, String name, String? tail) => db.insert(
    'accounts',
    {'id': id, 'name': name, 'tail': tail},
    conflictAlgorithm: ConflictAlgorithm.replace,
  );

  Future<List<Map<String, Object?>>> accountRows() =>
      db.query('accounts', orderBy: 'rowid');

  Future<void> deleteAccount(String id) =>
      db.delete('accounts', where: 'id = ?', whereArgs: [id]);

  Future<void> setSetting(String k, String? v) => v == null
      ? db.delete('settings', where: 'k = ?', whereArgs: [k])
      : db.insert('settings', {
          'k': k,
          'v': v,
        }, conflictAlgorithm: ConflictAlgorithm.replace);

  /// Whole database as plain maps, for the encrypted backup file.
  Future<Map<String, List<Map<String, Object?>>>> dump() async => {
    for (final t in const [
      'accounts',
      'txns',
      'categories',
      'people',
      'payees',
      'fixed',
      'settings',
    ])
      t: await db.query(t),
  };

  /// Replaces everything with a backup's content, in one transaction.
  /// Only known tables and columns with plain text/number values are
  /// accepted, so a crafted file can't inject SQL or odd data. Device-only
  /// state (an open payment, SMS sync position) is never taken from a file.
  /// Any problem throws before anything is deleted, or rolls the whole
  /// transaction back.
  Future<void> restore(Map<String, List<Map<String, Object?>>> data) async {
    for (final e in data.entries) {
      final allowed = kBackupColumns[e.key];
      if (allowed == null) throw const FormatException('Unknown table');
      for (final row in e.value) {
        for (final kv in row.entries) {
          if (!allowed.contains(kv.key)) {
            throw const FormatException('Unknown column');
          }
          final v = kv.value;
          if (v != null && v is! String && v is! int) {
            throw const FormatException('Bad value');
          }
        }
      }
    }
    await db.transaction((tx) async {
      for (final t in const [
        'txns',
        'payees',
        'fixed',
        'people',
        'categories',
        'settings',
        'accounts',
      ]) {
        await tx.delete(t);
      }
      for (final t in const [
        'accounts',
        'categories',
        'people',
        'payees',
        'fixed',
        'settings',
        'txns',
      ]) {
        for (final row in data[t] ?? const []) {
          if (t == 'settings' && _deviceOnlySettings.contains(row['k'])) {
            continue;
          }
          await tx.insert(t, row);
        }
      }
    });
  }
}

/// Tables and columns a backup file may contain.
const kBackupColumns = <String, Set<String>>{
  'accounts': {'id', 'name', 'tail'},
  'txns': {
    'id',
    'account_id',
    'at',
    'amount',
    'kind',
    'status',
    'source',
    'category_id',
    'sub',
    'person_id',
    'payee_vpa',
    'payee_name',
    'note',
    'upi_ref',
    'upi_txn_id',
    'raw_response',
    'fixed_id',
    'in_source',
  },
  'categories': {'id', 'grp', 'name', 'short', 'icon', 'ord', 'hidden'},
  'people': {'id', 'name', 'vpa', 'phone'},
  'payees': {'vpa', 'name', 'kind', 'category_id', 'sub', 'person_id'},
  'fixed': {
    'id',
    'name',
    'amount',
    'day',
    'start_month',
    'months',
    'payee_vpa',
  },
  'settings': {'k', 'v'},
};

const _deviceOnlySettings = {
  'pending',
  'sms_synced_to',
  'sms_matched',
  'sms_check',
  // A phone without a screen lock could never open a restored lock.
  'app_lock',
};
