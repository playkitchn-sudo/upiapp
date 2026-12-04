import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:file_picker/file_picker.dart';

import '../data/db.dart';

/// Encrypted backup file.
///
/// Layout: "PAUSEBK1" | salt (16) | nonce (12) | AES-256-GCM ciphertext | tag (16).
/// The key comes from the user's backup password through Argon2id
/// (19 MiB, 2 passes), so the file is useless without that password.
/// The header is authenticated too, so any change to the file is caught.
class Backup {
  static final _magic = ascii.encode('PAUSEBK1');
  static const _saltLen = 16, _nonceLen = 12, _macLen = 16;
  static final _kdf = Argon2id(
    parallelism: 1,
    memory: 19456,
    iterations: 2,
    hashLength: 32,
  );
  static final _aead = AesGcm.with256bits();

  static Future<SecretKey> _key(String password, List<int> salt) =>
      _kdf.deriveKeyFromPassword(password: password, nonce: salt);

  /// Encrypts a database dump.
  static Future<Uint8List> seal(
    Map<String, List<Map<String, Object?>>> dump,
    String password,
  ) async {
    final salt = SecretKeyData.random(length: _saltLen).bytes;
    final nonce = _aead.newNonce();
    final header = [..._magic, ...salt];
    final plain = utf8.encode(jsonEncode({'v': 1, 'data': dump}));
    final box = await _aead.encrypt(
      plain,
      secretKey: await _key(password, salt),
      nonce: nonce,
      aad: header,
    );
    return Uint8List.fromList([...header, ...box.concatenation()]);
  }

  /// Decrypts a backup file. Throws [BackupError] for a wrong password or a
  /// file that is not a Pause backup.
  static Future<Map<String, List<Map<String, Object?>>>> open(
    List<int> bytes,
    String password,
  ) async {
    final headLen = _magic.length + _saltLen;
    if (bytes.length < headLen + _nonceLen + _macLen)
      throw const BackupError.notBackup();
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) throw const BackupError.notBackup();
    }
    final header = bytes.sublist(0, headLen);
    final salt = bytes.sublist(_magic.length, headLen);
    final box = SecretBox.fromConcatenation(
      bytes.sublist(headLen),
      nonceLength: _nonceLen,
      macLength: _macLen,
    );
    final List<int> plain;
    try {
      plain = await _aead.decrypt(
        box,
        secretKey: await _key(password, salt),
        aad: header,
      );
    } on SecretBoxAuthenticationError {
      throw const BackupError.wrongPassword();
    }
    final Map<String, dynamic> data;
    try {
      final j = jsonDecode(utf8.decode(plain)) as Map<String, dynamic>;
      if (j['v'] != 1) throw const BackupError.notBackup();
      data = j['data'] as Map<String, dynamic>;
    } on BackupError {
      rethrow;
    } catch (_) {
      throw const BackupError.notBackup();
    }
    return {
      for (final e in data.entries)
        e.key: [
          for (final r in e.value as List) Map<String, Object?>.from(r as Map),
        ],
    };
  }

  /// Writes an encrypted backup through Android's "Save to" screen.
  /// False when cancelled.
  static Future<bool> export(Repo repo, String password, DateTime now) async {
    final bytes = await seal(await repo.dump(), password);
    const m = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final d = '${now.day.toString().padLeft(2, '0')}-${m[now.month - 1]}';
    return save('pause-backup-$d.pause', bytes);
  }

  /// Android's "Save to" screen; tests swap these two out.
  static Future<bool> Function(String name, Uint8List bytes) save = (
    name,
    bytes,
  ) async => await FilePicker.saveFile(fileName: name, bytes: bytes) != null;
  static Future<List<int>?> Function() pickBytes = () async {
    final f = await FilePicker.pickFile();
    return f == null ? null : await f.readAsBytes();
  };

  /// The bytes of a file the user picks, or null when cancelled.
  static Future<List<int>?> pick() => pickBytes();

  /// True when [bytes] start like a Pause backup (checked before asking
  /// for the password).
  static bool looksLikeBackup(List<int> bytes) {
    if (bytes.length < _magic.length + _saltLen + _nonceLen + _macLen) {
      return false;
    }
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return false;
    }
    return true;
  }
}

class BackupError implements Exception {
  const BackupError.wrongPassword() : wrongPassword = true;
  const BackupError.notBackup() : wrongPassword = false;
  final bool wrongPassword;

  @override
  String toString() => wrongPassword ? 'Wrong password' : 'Not a Pause backup';
}
