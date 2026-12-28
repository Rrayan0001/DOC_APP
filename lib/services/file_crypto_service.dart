import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as c;
import 'package:cryptography/cryptography.dart';
import 'package:path_provider/path_provider.dart';

import 'vault_store.dart';

/// Encrypts and decrypts stored document files (images & PDFs) at rest using
/// **AES-256-GCM** with the vault's master key from [VaultStore].
///
/// File envelope format:
///   `[5B magic "DAPP1"][12B nonce][16B GCM tag][ciphertext...]`
///
/// Legacy plaintext files are read transparently and can be upgraded in place
/// via [encryptLegacyFiles].
class FileCryptoService {
  FileCryptoService._();

  static final _magic = utf8.encode('DAPP1');
  static const _nonceLen = 12;
  static const _macLen = 16;
  static final _aesGcm = AesGcm.with256bits();

  /// Returns true if [bytes] begins with the encrypted file envelope magic.
  static bool isEncryptedBytes(Uint8List bytes) {
    if (bytes.length < _magic.length + _nonceLen + _macLen) return false;
    for (var i = 0; i < _magic.length; i++) {
      if (bytes[i] != _magic[i]) return false;
    }
    return true;
  }

  /// Returns true if the file at [path] appears to be encrypted.
  static bool isEncryptedFile(String path) {
    try {
      final f = File(path);
      if (!f.existsSync()) return false;
      final raf = f.openSync(mode: FileMode.read);
      try {
        final header = raf.readSync(_magic.length);
        if (header.length < _magic.length) return false;
        for (var i = 0; i < _magic.length; i++) {
          if (header[i] != _magic[i]) return false;
        }
        return true;
      } finally {
        raf.closeSync();
      }
    } catch (_) {
      return false;
    }
  }

  /// Encrypts [plaintext] using [keyBytes] (defaults to [VaultStore.masterKeyBytes]).
  static Future<Uint8List> encryptBytes(
    Uint8List plaintext, {
    Uint8List? keyBytes,
  }) async {
    final key = SecretKey(keyBytes ?? VaultStore.masterKeyBytes);
    final nonce = _aesGcm.newNonce();
    final box = await _aesGcm.encrypt(plaintext, secretKey: key, nonce: nonce);
    final out = BytesBuilder(copy: false)
      ..add(_magic)
      ..add(box.nonce)
      ..add(box.mac.bytes)
      ..add(box.cipherText);
    return out.toBytes();
  }

  /// Decrypts [data] if encrypted, or returns it unchanged if plaintext.
  static Future<Uint8List> decryptBytes(
    Uint8List data, {
    Uint8List? keyBytes,
  }) async {
    if (!isEncryptedBytes(data)) return data;
    final key = SecretKey(keyBytes ?? VaultStore.masterKeyBytes);
    final nonceStart = _magic.length;
    final macStart = nonceStart + _nonceLen;
    final ctStart = macStart + _macLen;

    final nonce = data.sublist(nonceStart, macStart);
    final macBytes = data.sublist(macStart, ctStart);
    final cipherText = data.sublist(ctStart);

    final box = SecretBox(cipherText, nonce: nonce, mac: Mac(macBytes));
    final plain = await _aesGcm.decrypt(box, secretKey: key);
    return Uint8List.fromList(plain);
  }

  /// Encrypts [sourceBytes] and writes them to [targetPath].
  static Future<String> writeEncryptedFile(
    String targetPath,
    Uint8List sourceBytes,
  ) async {
    final enc = await encryptBytes(sourceBytes);
    final file = File(targetPath);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(enc, flush: true);
    return targetPath;
  }

  /// Copies [sourcePath] into [targetPath] encrypted with AES-256-GCM.
  static Future<String> copyEncrypted(
    String sourcePath,
    String targetPath,
  ) async {
    final plain = await File(sourcePath).readAsBytes();
    return writeEncryptedFile(targetPath, plain);
  }

  /// Returns raw plaintext bytes for a stored document file (decrypting if
  /// needed, passing through if it's a legacy plaintext file).
  static Future<Uint8List> readPlainBytes(String storedPath) async {
    final bytes = await File(storedPath).readAsBytes();
    return decryptBytes(bytes);
  }

  /// Materializes a readable plaintext copy in a temporary cache directory so
  /// native libraries (ML Kit OCR, pdfrx, Image.file, share_plus) can read it.
  /// Legacy plaintext files are returned directly with zero extra I/O.
  static Future<String> materializeForRead(String storedPath) async {
    final file = File(storedPath);
    if (!file.existsSync()) return storedPath;
    if (!isEncryptedFile(storedPath)) return storedPath;

    final plain = await readPlainBytes(storedPath);
    final dir = await _cacheDir();
    final hash = c.sha256.convert(utf8.encode(storedPath)).toString().substring(0, 12);
    final ext = _extractExt(storedPath);
    final outFile = File('${dir.path}/$hash$ext');
    await outFile.writeAsBytes(plain, flush: true);
    return outFile.path;
  }

  static String _extractExt(String path) {
    var clean = path;
    if (clean.toLowerCase().endsWith('.enc')) {
      clean = clean.substring(0, clean.length - 4);
    }
    final dot = clean.lastIndexOf('.');
    if (dot >= 0 && dot > clean.lastIndexOf('/')) {
      return clean.substring(dot);
    }
    return '.bin';
  }

  /// Counts encrypted vs unencrypted document files currently in the vault.
  static ({int encrypted, int plaintext}) auditStoredFiles() {
    var enc = 0;
    var plain = 0;
    final seen = <String>{};
    for (var i = 0; i < VaultStore.documents.length; i++) {
      final raw = VaultStore.documents.getAt(i);
      if (raw is! Map) continue;
      final stored = raw['paths'];
      final paths = <String>{
        if (raw['path'] != null) raw['path'].toString(),
        if (stored is List) ...stored.map((e) => e.toString()),
      };
      for (final p in paths) {
        if (!seen.add(p) || !File(p).existsSync()) continue;
        if (isEncryptedFile(p)) {
          enc++;
        } else {
          plain++;
        }
      }
    }
    return (encrypted: enc, plaintext: plain);
  }

  /// Upgrades every legacy plaintext document file in the vault to AES-256-GCM
  /// encryption in place (preserves original filename extension before `.enc`).
  static Future<int> encryptLegacyFiles() async {
    var upgraded = 0;
    final box = VaultStore.documents;
    for (var i = 0; i < box.length; i++) {
      final raw = box.getAt(i);
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final oldPath = doc['path']?.toString();
      final stored = doc['paths'];
      final oldPaths = <String>[
        if (stored is List)
          ...stored.map((e) => e.toString())
        else
          ?oldPath,
      ];
      if (oldPaths.isEmpty) continue;

      final newPaths = <String>[];
      var changed = false;
      for (final p in oldPaths) {
        final f = File(p);
        if (!f.existsSync()) {
          newPaths.add(p);
          continue;
        }
        if (isEncryptedFile(p)) {
          newPaths.add(p);
          continue;
        }
        final plain = await f.readAsBytes();
        final encPath = p.toLowerCase().endsWith('.enc') ? p : '$p.enc';
        await writeEncryptedFile(encPath, plain);
        if (encPath != p && await f.exists()) {
          await f.delete();
        }
        newPaths.add(encPath);
        upgraded++;
        changed = true;
      }

      if (changed) {
        doc['paths'] = newPaths;
        doc['path'] = newPaths.first;
        await box.putAt(i, doc);
      }
    }
    return upgraded;
  }

  static Future<Directory> _cacheDir() async {
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}/docapp_view_cache');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  /// Deletes all temporary decrypted preview files & redacted share PNGs.
  static Future<void> cleanupTempFiles() async {
    final base = await getTemporaryDirectory();
    for (final name in const ['docapp_view_cache', 'govvault_redacted']) {
      final dir = Directory('${base.path}/$name');
      if (dir.existsSync()) {
        try {
          await dir.delete(recursive: true);
        } catch (_) {}
      }
    }
  }
}
