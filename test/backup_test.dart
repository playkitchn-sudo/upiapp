import 'package:flutter_test/flutter_test.dart';
import 'package:upispendtracker/backup/backup.dart';

void main() {
  final dump = {
    'settings': [
      {'k': 'name', 'v': 'Afsal'},
    ],
    'txns': [
      {'id': 'a', 'amount': 12000},
    ],
  };

  test('round trip with the right password', () async {
    final bytes = await Backup.seal(dump, 'correct horse');
    expect(String.fromCharCodes(bytes).contains('Afsal'), isFalse);
    final back = await Backup.open(bytes, 'correct horse');
    expect(back['settings']!.first['v'], 'Afsal');
    expect(back['txns']!.first['amount'], 12000);
  });

  test('wrong password and tampering are refused', () async {
    final bytes = await Backup.seal(dump, 'correct horse');
    expect(
      () => Backup.open(bytes, 'wrong'),
      throwsA(isA<BackupError>().having((e) => e.wrongPassword, 'wrong', true)),
    );
    final bad = [...bytes]..[bytes.length - 20] ^= 1;
    expect(
      () => Backup.open(bad, 'correct horse'),
      throwsA(isA<BackupError>()),
    );
    final salted = [...bytes]..[10] ^= 1;
    expect(
      () => Backup.open(salted, 'correct horse'),
      throwsA(isA<BackupError>()),
    );
    expect(
      () => Backup.open([1, 2, 3], 'x'),
      throwsA(
        isA<BackupError>().having((e) => e.wrongPassword, 'wrong', false),
      ),
    );
  });
}
