import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gov_vault/services/backup_service.dart';
import 'package:gov_vault/services/expiry_service.dart';
import 'package:gov_vault/services/file_crypto_service.dart';

void main() {
  group('FileCryptoService', () {
    final keyA = Uint8List.fromList(List.generate(32, (i) => i + 1));
    final keyB = Uint8List.fromList(List.generate(32, (i) => i + 50));

    test('round-trips plaintext through AES-256-GCM', () async {
      final plain = Uint8List.fromList(utf8.encode('Secret ID Document Bytes 1234'));
      final enc = await FileCryptoService.encryptBytes(plain, keyBytes: keyA);
      expect(FileCryptoService.isEncryptedBytes(enc), isTrue);
      expect(enc, isNot(equals(plain)));

      final dec = await FileCryptoService.decryptBytes(enc, keyBytes: keyA);
      expect(dec, equals(plain));
    });

    test('fails cleanly when decrypting with the wrong key', () async {
      final plain = Uint8List.fromList(utf8.encode('Card Data'));
      final enc = await FileCryptoService.encryptBytes(plain, keyBytes: keyA);
      expect(
        () => FileCryptoService.decryptBytes(enc, keyBytes: keyB),
        throwsA(anything),
      );
    });

    test('passes through unencrypted legacy bytes unchanged', () async {
      final legacy = Uint8List.fromList(utf8.encode('plain legacy pdf'));
      expect(FileCryptoService.isEncryptedBytes(legacy), isFalse);
      final out = await FileCryptoService.decryptBytes(legacy, keyBytes: keyA);
      expect(out, equals(legacy));
    });
  });

  group('BackupService envelope encryption', () {
    test('seals and opens ZIP payload with passphrase', () async {
      final payload = Uint8List.fromList(utf8.encode('PK-fake-zip-payload-data'));
      final sealed = await BackupService.sealBackupBytes(payload, 'my-strong-pass');
      final opened = await BackupService.openBackupBytes(sealed, 'my-strong-pass');
      expect(opened, equals(payload));
    });

    test('rejects wrong passphrase', () async {
      final payload = Uint8List.fromList(utf8.encode('PK-fake-zip'));
      final sealed = await BackupService.sealBackupBytes(payload, 'correct-pass');
      expect(
        () => BackupService.openBackupBytes(sealed, 'wrong-pass'),
        throwsA(isA<FormatException>()),
      );
    });

    test('rejects truncated/non-DOC_APP files', () async {
      expect(
        () => BackupService.openBackupBytes(Uint8List.fromList([1, 2, 3]), 'pass'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  group('ExpiryService', () {
    final now = DateTime(2026, 6, 15);

    test('parses card MM/YY expiry to end of month', () {
      final dt = ExpiryService.parseExpiry('07/26');
      expect(dt, isNotNull);
      expect(dt!.year, 2026);
      expect(dt.month, 7);
      expect(dt.day, 31);
    });

    test('detects expired, expiring soon, and valid docs', () {
      final expired = ExpiryService.evaluate(
        {'fields': {'expiry': '05/26'}},
        now: now,
      );
      expect(expired.state, ExpiryState.expired);
      expect(expired.badgeLabel, 'EXPIRED');

      final soon = ExpiryService.evaluate(
        {'fields': {'expiry': '07/26'}},
        now: now,
      );
      expect(soon.state, ExpiryState.expiringSoon);

      final valid = ExpiryService.evaluate(
        {'fields': {'expiry': '15/06/2028'}},
        now: now,
      );
      expect(valid.state, ExpiryState.valid);
    });

    test('summarizes vault expiry counts', () {
      final s = ExpiryService.summarize([
        {'fields': {'expiry': '01/25'}},
        {'fields': {'expiry': '07/26'}},
        {'fields': {'expiry': '08/29'}},
      ], now: now);
      expect(s.expired, 1);
      expect(s.expiringSoon, 1);
    });
  });
}
