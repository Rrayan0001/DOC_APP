import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../services/backup_service.dart';
import '../services/embedding_service.dart';
import '../services/file_crypto_service.dart';
import '../services/vault_analyzer_service.dart';
import '../services/vault_store.dart';
import '../theme/app_theme.dart';
import 'lock_screen.dart';

/// Unified Riptide pixel Settings screen:
///  - Encrypted phone-to-phone Backup & Restore (`.docapp`)
///  - Security (Change PIN, encrypt legacy files, clear temp cache)
///  - Internal Analyzer (Daily toggle, Quick Fix, Deep Rescan)
///  - Privacy & Display (Mask CVV/card digits, Theme mode, Smart Search)
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;
  String? _busyLabel;
  late ({int encrypted, int plaintext}) _fileAudit;

  @override
  void initState() {
    super.initState();
    _fileAudit = FileCryptoService.auditStoredFiles();
  }

  void _refreshAudit() {
    if (mounted) setState(() => _fileAudit = FileCryptoService.auditStoredFiles());
  }

  void _toast(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<String?> _askPassphrase({
    required String title,
    required String hint,
    bool confirm = false,
  }) async {
    final c1 = TextEditingController();
    final c2 = TextEditingController();
    String? err;

    return showDialog<String>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final p = ctx.palette;
          return Dialog(
            backgroundColor: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: p.border, width: 2),
                boxShadow: [
                  BoxShadow(
                    color: p.shadow,
                    offset: const Offset(4, 4),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: p.ink,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    hint,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      color: p.muted,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: c1,
                    obscureText: true,
                    autofocus: true,
                    style: TextStyle(color: p.ink),
                    decoration: const InputDecoration(labelText: 'Passphrase'),
                  ),
                  if (confirm) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: c2,
                      obscureText: true,
                      style: TextStyle(color: p.ink),
                      decoration: const InputDecoration(
                        labelText: 'Confirm passphrase',
                      ),
                    ),
                  ],
                  if (err != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      err!,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: p.danger,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('CANCEL'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () {
                          final v1 = c1.text.trim();
                          if (v1.length < 4) {
                            setDialogState(
                              () => err = 'Use at least 4 characters',
                            );
                            return;
                          }
                          if (confirm && v1 != c2.text.trim()) {
                            setDialogState(
                              () => err = 'Passphrases do not match',
                            );
                            return;
                          }
                          Navigator.pop(ctx, v1);
                        },
                        child: const Text('CONTINUE'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _exportBackup() async {
    final pass = await _askPassphrase(
      title: 'EXPORT ENCRYPTED BACKUP',
      hint:
          'Creates one AES-256-GCM encrypted .docapp file containing all documents, cards, and portals. Save this passphrase — you need it on your new phone.',
      confirm: true,
    );
    if (pass == null) return;

    setState(() {
      _busy = true;
      _busyLabel = 'Encrypting backup…';
    });
    VaultStore.suspendAutoLock = true;
    try {
      final path = await BackupService.exportBackup(pass);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(path)],
          text: 'DOC_APP Encrypted Vault Backup',
        ),
      );
      _toast('Encrypted backup ready');
    } catch (e) {
      _toast('Backup failed: $e');
    } finally {
      VaultStore.suspendAutoLock = false;
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _restoreBackup() async {
    VaultStore.suspendAutoLock = true;
    String? pickedPath;
    try {
      final picked = await FilePicker.pickFiles();
      if (picked.isEmpty || picked.first.path == null) return;
      pickedPath = picked.first.path!;
    } finally {
      VaultStore.suspendAutoLock = false;
    }

    if (!mounted) return;
    final pass = await _askPassphrase(
      title: 'RESTORE BACKUP',
      hint:
          'Enter the passphrase used when exporting this .docapp backup. Existing documents are kept (duplicates skipped).',
    );
    if (pass == null) return;

    setState(() {
      _busy = true;
      _busyLabel = 'Decrypting & restoring vault…';
    });
    try {
      final report = await BackupService.importBackup(pickedPath, pass);
      _refreshAudit();
      _toast(report.summary);
    } catch (e) {
      _toast('Restore failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _encryptLegacyFiles() async {
    setState(() {
      _busy = true;
      _busyLabel = 'Encrypting stored files…';
    });
    try {
      final count = await FileCryptoService.encryptLegacyFiles();
      _refreshAudit();
      _toast(
        count == 0
            ? 'All stored files are already AES-256 encrypted'
            : 'Encrypted $count file${count == 1 ? '' : 's'} with AES-256-GCM',
      );
    } catch (e) {
      _toast('Encryption failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _clearCache() async {
    await FileCryptoService.cleanupTempFiles();
    _toast('Temporary preview & redaction cache cleared');
  }

  Future<void> _changePin() async {
    final cur = TextEditingController();
    final n1 = TextEditingController();
    final n2 = TextEditingController();
    String? err;

    final updated = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final p = ctx.palette;
          return Dialog(
            backgroundColor: Colors.transparent,
            child: Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: BorderRadius.circular(4),
                border: Border.all(color: p.border, width: 2),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CHANGE PIN',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: p.ink,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: cur,
                    obscureText: true,
                    maxLength: 4,
                    keyboardType: TextInputType.number,
                    style: TextStyle(color: p.ink),
                    decoration: const InputDecoration(
                      labelText: 'Current 4-digit PIN',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: n1,
                    obscureText: true,
                    maxLength: 4,
                    keyboardType: TextInputType.number,
                    style: TextStyle(color: p.ink),
                    decoration: const InputDecoration(
                      labelText: 'New 4-digit PIN',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: n2,
                    obscureText: true,
                    maxLength: 4,
                    keyboardType: TextInputType.number,
                    style: TextStyle(color: p.ink),
                    decoration: const InputDecoration(
                      labelText: 'Confirm new PIN',
                      counterText: '',
                    ),
                  ),
                  if (err != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      err!,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: p.danger,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('CANCEL'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () async {
                          final ok = await PinHelper.verify(cur.text.trim());
                          if (!ok) {
                            setDialogState(() => err = 'Current PIN is wrong');
                            return;
                          }
                          final next = n1.text.trim();
                          if (!RegExp(r'^\d{4}$').hasMatch(next)) {
                            setDialogState(
                              () => err = 'New PIN must be 4 digits',
                            );
                            return;
                          }
                          if (next != n2.text.trim()) {
                            setDialogState(() => err = 'New PINs do not match');
                            return;
                          }
                          await PinHelper.setPin(next);
                          if (ctx.mounted) Navigator.pop(ctx, true);
                        },
                        child: const Text('UPDATE'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (updated == true) _toast('PIN updated successfully');
  }

  Future<void> _runAnalyzer({required bool deep}) async {
    setState(() {
      _busy = true;
      _busyLabel = deep ? 'Running deep OCR rescan…' : 'Analyzing vault…';
    });
    try {
      final report = await VaultAnalyzerService.instance.analyzeAll(
        rescanMissingOcr: true,
        rescanAllImages: deep,
      );
      _toast(report.summary);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final svc = VaultAnalyzerService.instance;
    final emb = EmbeddingService.instance;

    return Scaffold(
      backgroundColor: p.canvas,
      appBar: AppBar(
        backgroundColor: p.surface,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: Container(height: 2, color: p.border),
        ),
        leading: Padding(
          padding: const EdgeInsets.all(10),
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              decoration: BoxDecoration(
                color: p.surfaceAlt,
                border: Border.all(color: p.border, width: 2),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Icon(Icons.arrow_back, color: p.ink, size: 18),
            ),
          ),
        ),
        title: Text(
          'SETTINGS',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: p.ink,
            letterSpacing: 2,
          ),
        ),
      ),
      body: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _sectionTitle('PHONE TRANSFER & BACKUP'),
              _card(
                children: [
                  _tile(
                    icon: Icons.upload_outlined,
                    title: 'Export Encrypted Backup',
                    subtitle: 'Save/share one .docapp file to move to a new phone',
                    onTap: _exportBackup,
                  ),
                  _divider(),
                  _tile(
                    icon: Icons.download_outlined,
                    title: 'Restore From Backup',
                    subtitle: 'Import a .docapp archive using its passphrase',
                    onTap: _restoreBackup,
                  ),
                ],
              ),

              const SizedBox(height: 18),
              _sectionTitle('SECURITY & ENCRYPTION'),
              _card(
                children: [
                  _tile(
                    icon: Icons.pin_outlined,
                    title: 'Change Vault PIN',
                    subtitle: 'Update your 4-digit unlock PIN',
                    onTap: _changePin,
                  ),
                  _divider(),
                  _tile(
                    icon: Icons.enhanced_encryption_outlined,
                    title: 'Encrypt Stored Files',
                    subtitle:
                        '${_fileAudit.encrypted} encrypted • ${_fileAudit.plaintext} legacy plaintext',
                    trailing: _fileAudit.plaintext > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: p.danger.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(color: p.danger, width: 1),
                            ),
                            child: Text(
                              'FIX',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: p.danger,
                              ),
                            ),
                          )
                        : Icon(Icons.verified_outlined, color: p.success, size: 18),
                    onTap: _encryptLegacyFiles,
                  ),
                  _divider(),
                  _toggleTile(
                    icon: Icons.visibility_off_outlined,
                    title: 'Mask CVV & Card Digits',
                    subtitle: 'Hide sensitive numbers until you tap reveal',
                    value: VaultStore.maskSensitive,
                    onChanged: (v) {
                      VaultStore.maskSensitive = v;
                      setState(() {});
                    },
                  ),
                  _divider(),
                  _tile(
                    icon: Icons.cleaning_services_outlined,
                    title: 'Clear Temp Cache',
                    subtitle: 'Wipe decrypted preview & redaction PNGs',
                    onTap: _clearCache,
                  ),
                ],
              ),

              const SizedBox(height: 18),
              _sectionTitle('INTERNAL ANALYZER'),
              _card(
                children: [
                  _toggleTile(
                    icon: Icons.schedule_outlined,
                    title: 'Daily Auto-Analysis',
                    subtitle: 'Audit cards & IDs automatically every 24h',
                    value: svc.autoDailyEnabled,
                    onChanged: (v) {
                      svc.autoDailyEnabled = v;
                      setState(() {});
                    },
                  ),
                  _divider(),
                  _tile(
                    icon: Icons.auto_fix_high_outlined,
                    title: 'Quick Fix All',
                    subtitle: svc.lastSummary ?? 'Re-parse OCR & fix cards',
                    onTap: () => _runAnalyzer(deep: false),
                  ),
                  _divider(),
                  _tile(
                    icon: Icons.document_scanner_outlined,
                    title: 'Deep Rescan (Re-OCR)',
                    subtitle: 'Re-run ML Kit OCR across every image/PDF',
                    onTap: () => _runAnalyzer(deep: true),
                  ),
                ],
              ),

              const SizedBox(height: 18),
              _sectionTitle('DISPLAY & AI'),
              _card(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'THEME',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: p.muted,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            for (final mode in const [
                              ThemeMode.dark,
                              ThemeMode.light,
                              ThemeMode.system,
                            ])
                              Expanded(
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    right: mode == ThemeMode.system ? 0 : 8,
                                  ),
                                  child: GestureDetector(
                                    onTap: () {
                                      themeModeNotifier.value = mode;
                                      setState(() {});
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: themeModeNotifier.value == mode
                                            ? p.accent
                                            : p.surfaceAlt,
                                        borderRadius: BorderRadius.circular(4),
                                        border: Border.all(
                                          color: themeModeNotifier.value == mode
                                              ? p.highlight
                                              : p.border,
                                          width: 1.5,
                                        ),
                                      ),
                                      child: Text(
                                        mode.name.toUpperCase(),
                                        style: TextStyle(
                                          fontFamily: 'Poppins',
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: themeModeNotifier.value == mode
                                              ? p.onAccent
                                              : p.ink,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  _divider(),
                  _tile(
                    icon: Icons.psychology_outlined,
                    title: 'On-Device Semantic AI',
                    subtitle: 'Status: ${emb.status.name.toUpperCase()} (MiniLM-L6-v2)',
                    onTap: () {
                      _toast(
                        emb.isReady
                            ? 'MiniLM AI is active and running offline'
                            : 'Type 2+ characters in Search to enable or retry AI',
                      );
                    },
                  ),
                ],
              ),

              const SizedBox(height: 18),
              Center(
                child: Text(
                  'DOC_APP v1.0.0 • RIPTIDE PIXEL • 100% OFFLINE',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: p.faint,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
          if (_busy)
            Positioned.fill(
              child: ColoredBox(
                color: RiptideColors.abyss.withValues(alpha: 0.72),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 18,
                    ),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: p.accent, width: 2),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: p.accent),
                        const SizedBox(height: 12),
                        Text(
                          _busyLabel ?? 'Working…',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: p.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String text) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Inter',
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: p.accent,
          letterSpacing: 1.6,
        ),
      ),
    );
  }

  Widget _card({required List<Widget> children}) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: p.border, width: 2),
        boxShadow: [
          BoxShadow(
            color: p.shadow,
            offset: const Offset(3, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: Column(children: children),
    );
  }

  Widget _divider() => Divider(height: 1, thickness: 1, color: context.palette.hairline);

  Widget _tile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    final p = context.palette;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        child: Row(
          children: [
            Icon(icon, color: p.accent, size: 20),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: p.ink,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      color: p.muted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing ?? Icon(Icons.chevron_right, color: p.faint, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _toggleTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: p.accent, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: p.ink,
                  ),
                ),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    color: p.muted,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: p.onAccent,
            activeTrackColor: p.accent,
          ),
        ],
      ),
    );
  }
}
