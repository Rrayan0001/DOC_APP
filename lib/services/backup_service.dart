import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:cryptography/cryptography.dart';
import 'package:path_provider/path_provider.dart';

import 'file_crypto_service.dart';
import 'vault_store.dart';

/// Result returned after restoring a `.docapp` encrypted backup archive.
class RestoreReport {
  const RestoreReport({
    required this.docsAdded,
    required this.docsSkipped,
    required this.sitesAdded,
    required this.filesRestored,
  });

  final int docsAdded;
  final int docsSkipped;
  final int sitesAdded;
  final int filesRestored;

  String get summary =>
      'Restored $docsAdded doc${docsAdded == 1 ? '' : 's'} ($filesRestored file${filesRestored == 1 ? '' : 's'}) • $sitesAdded portal${sitesAdded == 1 ? '' : 's'}'
      '${docsSkipped > 0 ? ' • skipped $docsSkipped duplicate${docsSkipped == 1 ? '' : 's'}' : ''}';
}

/// Offline phone-to-phone backup & restore for `DOC_APP`.
///
/// Packs all vault metadata, extracted fields, tags, pinned flags, portal
/// bookmarks, and decrypted document binaries into a ZIP archive, then seals
/// it with **PBKDF2-HMAC-SHA256** (100,000 iterations, 16-byte random salt) +
/// **AES-256-GCM** (12-byte random nonce, 16-byte MAC tag).
///
/// Format:
///   `[8B magic "DAPPBKP1"][16B salt][12B nonce][16B mac][ciphertext...]`
class BackupService {
  BackupService._();

  static final _magic = utf8.encode('DAPPBKP1');
  static const _saltLen = 16;
  static const _nonceLen = 12;
  static const _macLen = 16;
  static const _iterations = 100000;
  static final _aesGcm = AesGcm.with256bits();
  static final _rand = Random.secure();

  /// Derives a 256-bit key from [passphrase] and [salt].
  static Future<SecretKey> _deriveKey(String passphrase, List<int> salt) {
    final pbkdf2 = Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: _iterations,
      bits: 256,
    );
    return pbkdf2.deriveKey(
      secretKey: SecretKey(utf8.encode(passphrase)),
      nonce: salt,
    );
  }

  /// Creates an encrypted `.docapp` backup file in temp storage and returns its path.
  static Future<String> exportBackup(String passphrase) async {
    if (passphrase.trim().length < 4) {
      throw ArgumentError('Passphrase must be at least 4 characters');
    }
    final zipBytes = await buildBackupZipBytes();
    final sealed = await sealBackupBytes(zipBytes, passphrase);

    final dir = await getTemporaryDirectory();
    final outDir = Directory('${dir.path}/docapp_backups');
    if (!outDir.existsSync()) outDir.createSync(recursive: true);

    final now = DateTime.now();
    final stamp =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final file = File('${outDir.path}/DOC_APP_backup_$stamp.docapp');
    await file.writeAsBytes(sealed, flush: true);
    return file.path;
  }

  /// Builds the unencrypted ZIP payload bytes from the current Hive vault.
  static Future<Uint8List> buildBackupZipBytes() async {
    final archive = Archive();
    final docsManifest = <Map<String, dynamic>>[];

    for (var i = 0; i < VaultStore.documents.length; i++) {
      final raw = VaultStore.documents.getAt(i);
      if (raw is! Map) continue;
      final doc = Map<String, dynamic>.from(raw);
      final stored = doc['paths'];
      final origPaths = <String>[
        if (stored is List)
          ...stored.map((e) => e.toString())
        else if (doc['path'] != null)
          doc['path'].toString(),
      ];

      final archivedFiles = <Map<String, String>>[];
      for (var j = 0; j < origPaths.length; j++) {
        final p = origPaths[j];
        final f = File(p);
        if (!f.existsSync()) continue;
        final plainBytes = await FileCryptoService.readPlainBytes(p);
        var baseName = p.split('/').last;
        if (baseName.toLowerCase().endsWith('.enc')) {
          baseName = baseName.substring(0, baseName.length - 4);
        }
        final entryName = 'files/${i}_${j}_$baseName';
        archive.addFile(ArchiveFile(entryName, plainBytes.length, plainBytes));
        archivedFiles.add({'entry': entryName, 'name': baseName});
      }

      doc.remove('path');
      doc.remove('paths');
      doc['backupFiles'] = archivedFiles;
      docsManifest.add(doc);
    }

    final sitesManifest = <Map<String, dynamic>>[];
    for (var i = 0; i < VaultStore.sites.length; i++) {
      final raw = VaultStore.sites.getAt(i);
      if (raw is Map) {
        sitesManifest.add(Map<String, dynamic>.from(raw));
      }
    }

    final manifestJson = jsonEncode({
      'version': 1,
      'app': 'DOC_APP',
      'exportedAt': DateTime.now().toIso8601String(),
      'documents': docsManifest,
      'sites': sitesManifest,
    });
    final manifestBytes = utf8.encode(manifestJson);
    archive.addFile(
      ArchiveFile('manifest.json', manifestBytes.length, manifestBytes),
    );

    final encoded = ZipEncoder().encode(archive);
    return Uint8List.fromList(encoded);
  }

  /// Encrypts raw ZIP bytes with PBKDF2 + AES-256-GCM.
  static Future<Uint8List> sealBackupBytes(
    Uint8List zipBytes,
    String passphrase,
  ) async {
    final salt = List<int>.generate(_saltLen, (_) => _rand.nextInt(256));
    final key = await _deriveKey(passphrase, salt);
    final nonce = _aesGcm.newNonce();
    final box = await _aesGcm.encrypt(zipBytes, secretKey: key, nonce: nonce);

    return (BytesBuilder(copy: false)
          ..add(_magic)
          ..add(salt)
          ..add(box.nonce)
          ..add(box.mac.bytes)
          ..add(box.cipherText))
        .toBytes();
  }

  /// Decrypts a `.docapp` backup envelope using [passphrase].
  static Future<Uint8List> openBackupBytes(
    Uint8List sealed,
    String passphrase,
  ) async {
    final headerLen = _magic.length + _saltLen + _nonceLen + _macLen;
    if (sealed.length < headerLen) {
      throw const FormatException('Invalid or truncated backup file');
    }
    for (var i = 0; i < _magic.length; i++) {
      if (sealed[i] != _magic[i]) {
        throw const FormatException('Not a valid DOC_APP backup file');
      }
    }
    final saltStart = _magic.length;
    final nonceStart = saltStart + _saltLen;
    final macStart = nonceStart + _nonceLen;
    final ctStart = macStart + _macLen;

    final salt = sealed.sublist(saltStart, nonceStart);
    final nonce = sealed.sublist(nonceStart, macStart);
    final mac = sealed.sublist(macStart, ctStart);
    final cipherText = sealed.sublist(ctStart);

    final key = await _deriveKey(passphrase, salt);
    try {
      final plain = await _aesGcm.decrypt(
        SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
        secretKey: key,
      );
      return Uint8List.fromList(plain);
    } on SecretBoxAuthenticationError {
      throw const FormatException('Wrong passphrase or corrupted backup');
    }
  }

  /// Restores a `.docapp` backup file into the current phone's vault,
  /// re-encrypting every document file with this device's own master key.
  static Future<RestoreReport> importBackup(
    String filePath,
    String passphrase,
  ) async {
    final sealed = await File(filePath).readAsBytes();
    final zipBytes = await openBackupBytes(sealed, passphrase);
    final archive = ZipDecoder().decodeBytes(zipBytes);

    final manifestFile = archive.findFile('manifest.json');
    if (manifestFile == null) {
      throw const FormatException('Backup is missing manifest.json');
    }
    final manifest =
        jsonDecode(utf8.decode(manifestFile.content as List<int>))
            as Map<String, dynamic>;

    final existingIds = <String>{};
    for (var i = 0; i < VaultStore.documents.length; i++) {
      final d = VaultStore.documents.getAt(i);
      if (d is Map && d['id'] != null) existingIds.add(d['id'].toString());
    }

    final folder = await getApplicationDocumentsDirectory();
    var docsAdded = 0;
    var docsSkipped = 0;
    var filesRestored = 0;

    final docs = manifest['documents'];
    if (docs is List) {
      for (final item in docs) {
        if (item is! Map) continue;
        final doc = Map<String, dynamic>.from(item);
        final id = (doc['id'] ?? VaultStore.newId()).toString();
        if (existingIds.contains(id)) {
          docsSkipped++;
          continue;
        }
        doc['id'] = id;

        final backupFiles = doc.remove('backupFiles');
        final newPaths = <String>[];
        if (backupFiles is List) {
          for (var j = 0; j < backupFiles.length; j++) {
            final bf = backupFiles[j];
            if (bf is! Map) continue;
            final entryName = bf['entry']?.toString();
            final origName = (bf['name'] ?? 'doc_$j').toString();
            if (entryName == null) continue;
            final entry = archive.findFile(entryName);
            if (entry == null) continue;

            final targetPath =
                '${folder.path}/${DateTime.now().millisecondsSinceEpoch}_${docsAdded}_${j}_$origName.enc';
            await FileCryptoService.writeEncryptedFile(
              targetPath,
              Uint8List.fromList(entry.content as List<int>),
            );
            newPaths.add(targetPath);
            filesRestored++;
          }
        }

        if (newPaths.isEmpty) continue;
        doc['path'] = newPaths.first;
        doc['paths'] = newPaths;
        await VaultStore.documents.add(doc);
        existingIds.add(id);
        docsAdded++;
      }
    }

    final existingUrls = <String>{};
    for (var i = 0; i < VaultStore.sites.length; i++) {
      final s = VaultStore.sites.getAt(i);
      if (s is Map && s['url'] != null) {
        existingUrls.add(s['url'].toString().toLowerCase());
      }
    }

    var sitesAdded = 0;
    final sites = manifest['sites'];
    if (sites is List) {
      for (final item in sites) {
        if (item is! Map) continue;
        final url = item['url']?.toString() ?? '';
        if (url.isEmpty || existingUrls.contains(url.toLowerCase())) continue;
        await VaultStore.sites.add({
          'name': item['name']?.toString() ?? url,
          'url': url,
        });
        existingUrls.add(url.toLowerCase());
        sitesAdded++;
      }
    }

    return RestoreReport(
      docsAdded: docsAdded,
      docsSkipped: docsSkipped,
      sitesAdded: sitesAdded,
      filesRestored: filesRestored,
    );
  }
}
