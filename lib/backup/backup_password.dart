import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Where the backup password is kept after it is set once: Android's
/// encrypted storage on this phone only, never in the database or the
/// backup file itself.
abstract class PasswordStore {
  Future<String?> read();
  Future<void> write(String pw);
}

class _SecureStore implements PasswordStore {
  static const _s = FlutterSecureStorage(
    aOptions: AndroidOptions(resetOnError: false),
  );
  static const _k = 'backup_password';
  @override
  Future<String?> read() async {
    try {
      return await _s.read(key: _k);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(String pw) async {
    try {
      await _s.write(key: _k, value: pw);
    } catch (_) {}
  }
}

/// In-memory store for tests.
class MemoryPasswordStore implements PasswordStore {
  String? pw;
  @override
  Future<String?> read() async => pw;
  @override
  Future<void> write(String p) async => pw = p;
}

class BackupPassword {
  static PasswordStore store = _SecureStore();

  static const minLength = 8;

  /// At least 8 characters, and not a common or trivial password
  /// (Afsal, Dec 4).
  static bool strong(String pw) {
    if (pw.length < minLength) return false;
    final l = pw.toLowerCase();
    if (_common.contains(l)) return false;
    if (l.split('').toSet().length < 3) return false; // 11111111, abababab
    if (_isRun(l, '0123456789') || _isRun(l, 'abcdefghijklmnopqrstuvwxyz')) {
      return false;
    }
    if (_isRun(l, 'qwertyuiop') || _isRun(l, 'asdfghjkl')) return false;
    return true;
  }

  /// Every character continues a run like 12345678, 87654321 or abcdefgh.
  static bool _isRun(String s, String seq) {
    final all = '$seq$seq';
    final back = all.split('').reversed.join();
    return all.contains(s) || back.contains(s);
  }

  static const _common = {
    'password',
    'password1',
    'password12',
    'password123',
    'passw0rd',
    'p@ssw0rd',
    'iloveyou',
    'iloveyou1',
    'qwerty123',
    'qwerty12',
    'abc12345',
    'abcd1234',
    'asdf1234',
    'zxcvbnm1',
    'admin123',
    'welcome1',
    'welcome123',
    'india123',
    'india@123',
    'pass1234',
    'pass@123',
    'test1234',
    'letmein1',
    'sunshine',
    'princess',
    'football',
    'baseball',
    'whatever',
    'trustno1',
    'starwars',
    'superman',
    'computer',
    'internet',
    'samsung1',
    'iphone12',
    'monkey123',
    'dragon123',
    'master123',
    'secret12',
    'changeme',
    '12345678a',
    '1q2w3e4r',
    '1qaz2wsx',
    'q1w2e3r4',
    'aaaa1111',
    '11223344',
    '12341234',
    '12121212',
    '00000000a',
    'pause123',
    'pausebackup',
    'backup123',
  };
}
