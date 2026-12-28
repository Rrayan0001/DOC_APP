import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:hive_flutter/hive_flutter.dart';

import '../theme/app_theme.dart' show themeModeNotifier;

/// Central access point for the app's encrypted data.
///
/// All Hive boxes are AES-256 encrypted with a key generated on first run and
/// stored in the platform secure storage (Keychain / Keystore). Existing
/// unencrypted data from older versions is migrated in place.
class VaultStore {
  VaultStore._();

  static late final Box documents;
  static late final Box sites;
  static late final Box settings;

  /// Raw 32-byte AES-256 master key (held in memory while unlocked for
  /// encrypting/decrypting stored PDFs and images at rest).
  static late Uint8List masterKeyBytes;

  /// Set to true while a native file-picker / scanner / share flow is running,
  /// so returning to the app does not immediately re-lock it.
  static bool suspendAutoLock = false;

  static const _keyName = 'hive_key';
  static const _maskKey = 'maskSensitive';
  static final Random _random = Random.secure();

  static Future<void> init() async {
    await Hive.initFlutter();
    const secure = FlutterSecureStorage();
    final keyStr = await secure.read(key: _keyName);

    if (keyStr == null) {
      final legacyDocs = await _readLegacyBox('documents');
      final legacySites = await _readLegacyBox('sites');
      final rawKey = Hive.generateSecureKey();
      masterKeyBytes = Uint8List.fromList(rawKey);
      final newKey = base64Encode(rawKey);
      await secure.write(key: _keyName, value: newKey);
      final cipher = HiveAesCipher(rawKey);
      documents = await Hive.openBox('documents', encryptionCipher: cipher);
      sites = await Hive.openBox('sites', encryptionCipher: cipher);
      settings = await Hive.openBox('settings', encryptionCipher: cipher);
      for (final value in legacyDocs) {
        await documents.add(value);
      }
      for (final value in legacySites) {
        await sites.add(value);
      }
    } else {
      final rawKey = base64Decode(keyStr);
      masterKeyBytes = Uint8List.fromList(rawKey);
      final cipher = HiveAesCipher(rawKey);
      documents = await Hive.openBox('documents', encryptionCipher: cipher);
      sites = await Hive.openBox('sites', encryptionCipher: cipher);
      settings = await Hive.openBox('settings', encryptionCipher: cipher);
    }

    await _migrateDocIds();
    _restoreThemeMode();

    if (sites.isEmpty) {
      await sites.add({
        'name': 'DigiLocker',
        'url': 'https://www.digilocker.gov.in',
      });
      await sites.add({
        'name': 'Income Tax',
        'url': 'https://www.incometax.gov.in',
      });
      await sites.add({
        'name': 'UIDAI (Aadhaar)',
        'url': 'https://uidai.gov.in',
      });
      await sites.add({'name': 'Parivahan', 'url': 'https://parivahan.gov.in'});
      await sites.add({'name': 'EPFO', 'url': 'https://www.epfindia.gov.in'});
    }
  }

  /// Whether sensitive fields (CVV & middle card digits) are masked by default.
  static bool get maskSensitive {
    final v = settings.get(_maskKey);
    return v is bool ? v : true;
  }

  static set maskSensitive(bool value) {
    settings.put(_maskKey, value);
  }

  static Future<List<dynamic>> _readLegacyBox(String name) async {
    try {
      final box = await Hive.openBox(name);
      final values = box.values.toList();
      await box.deleteFromDisk();
      return values;
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _migrateDocIds() async {
    for (var i = 0; i < documents.length; i++) {
      final doc = documents.getAt(i);
      if (doc is Map && doc['id'] == null) {
        final updated = Map<String, dynamic>.from(doc);
        updated['id'] = newId();
        await documents.putAt(i, updated);
      }
    }
  }

  static void _restoreThemeMode() {
    final saved = settings.get('themeMode');
    if (saved is String) {
      for (final mode in ThemeMode.values) {
        if (mode.name == saved) {
          themeModeNotifier.value = mode;
          break;
        }
      }
    } else {
      themeModeNotifier.value = ThemeMode.dark;
    }
    themeModeNotifier.addListener(() {
      settings.put('themeMode', themeModeNotifier.value.name);
    });
  }

  static String newId() =>
      '${DateTime.now().microsecondsSinceEpoch}_${_random.nextInt(10000)}';

  static Map<String, dynamic>? docById(String id) {
    for (var i = 0; i < documents.length; i++) {
      final doc = documents.getAt(i);
      if (doc is Map && doc['id'] == id) {
        return Map<String, dynamic>.from(doc);
      }
    }
    return null;
  }

  static int indexOfDoc(String id) {
    for (var i = 0; i < documents.length; i++) {
      final doc = documents.getAt(i);
      if (doc is Map && doc['id'] == id) return i;
    }
    return -1;
  }
}
