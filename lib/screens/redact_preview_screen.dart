import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../services/file_crypto_service.dart';
import '../services/redaction_service.dart';
import '../services/vault_store.dart';
import '../theme/app_theme.dart';

/// Shows a live-redacted copy of the document (sensitive regions destroyed by
/// pixelation) with toggles for each field category, then lets the user share
/// the redacted copy — or the original if they insist.
class RedactPreviewScreen extends StatefulWidget {
  const RedactPreviewScreen({
    super.key,
    required this.title,
    required this.paths,
    required this.knownFields,
  });

  final String title;
  final List<String> paths;
  final Map<String, dynamic> knownFields;

  @override
  State<RedactPreviewScreen> createState() => _RedactPreviewScreenState();
}

class _RedactPreviewScreenState extends State<RedactPreviewScreen> {
  final Set<RedactField> _selected = {RedactField.numbers};
  List<String> _redacted = [];
  bool _processing = false;
  bool _nothingFound = false;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _generate();
  }

  @override
  void dispose() {
    RedactionService.cleanupTempFiles();
    super.dispose();
  }

  Future<void> _generate() async {
    final gen = ++_generation;
    setState(() => _processing = true);
    final result = await RedactionService.redactFiles(
      paths: widget.paths,
      fields: _selected,
      knownFields: widget.knownFields,
    );
    if (!mounted || gen != _generation) return;
    setState(() {
      _redacted = result;
      _processing = false;
      _nothingFound = result.isEmpty;
    });
  }

  void _toggle(RedactField field) {
    if (_processing) return;
    setState(() {
      if (_selected.contains(field)) {
        if (_selected.length > 1 || field == RedactField.numbers) {
          // Always keep at least one selection.
          if (_selected.length > 1) _selected.remove(field);
        }
      } else {
        _selected.add(field);
      }
    });
    _generate();
  }

  void _shareRedacted() {
    if (_redacted.isEmpty) return;
    VaultStore.suspendAutoLock = true;
    SharePlus.instance
        .share(
          ShareParams(
            files: [for (final p in _redacted) XFile(p)],
            text: '${widget.title} (redacted)',
          ),
        )
        .whenComplete(() => VaultStore.suspendAutoLock = false);
  }

  Future<void> _shareOriginal() async {
    VaultStore.suspendAutoLock = true;
    try {
      final readable = <XFile>[];
      for (final p in widget.paths) {
        final out = await FileCryptoService.materializeForRead(p);
        readable.add(XFile(out));
      }
      if (readable.isEmpty) return;
      await SharePlus.instance.share(
        ShareParams(files: readable, text: widget.title),
      );
    } finally {
      VaultStore.suspendAutoLock = false;
    }
  }

  String _label(RedactField f) {
    switch (f) {
      case RedactField.numbers:
        return 'NUMBERS';
      case RedactField.name:
        return 'NAME';
      case RedactField.dob:
        return 'DOB';
      case RedactField.address:
        return 'ADDRESS';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.palette.canvas,
      appBar: AppBar(
        backgroundColor: context.palette.surface,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(2),
          child: Container(height: 2, color: context.palette.border),
        ),
        leading: Padding(
          padding: const EdgeInsets.all(10),
          child: GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Container(
              decoration: BoxDecoration(
                color: context.palette.surfaceAlt,
                border: Border.all(color: context.palette.border, width: 2),
                borderRadius: BorderRadius.circular(4),
                boxShadow: [
                  BoxShadow(
                    color: context.palette.shadow,
                    offset: const Offset(2, 2),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Icon(
                Icons.arrow_back,
                color: context.palette.ink,
                size: 18,
              ),
            ),
          ),
        ),
        title: Text(
          'REDACT & SHARE',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: context.palette.ink,
            letterSpacing: 1,
          ),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Field toggles ────────────────────────────────────────────────
          Container(
            color: context.palette.surface,
            padding: EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'DESTROY WHAT YOU SHARE',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: context.palette.muted,
                    letterSpacing: 1.5,
                  ),
                ),
                SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final f in RedactField.values) _chip(f)],
                ),
              ],
            ),
          ),
          Container(height: 2, color: context.palette.border),

          // ── Preview ──────────────────────────────────────────────────────
          Expanded(
            child: _processing
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          strokeWidth: 3,
                          color: context.palette.accent,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'DESTROYING SENSITIVE DATA…',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: context.palette.muted,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                  )
                : _nothingFound
                ? _emptyState()
                : PageView.builder(
                    itemCount: _redacted.length,
                    itemBuilder: (_, i) => Container(
                      color: RiptideColors.abyss,
                      padding: const EdgeInsets.all(8),
                      child: InteractiveViewer(
                        maxScale: 4,
                        child: Center(
                          child: Image.file(
                            File(_redacted[i]),
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ),
                  ),
          ),

          // ── Actions ──────────────────────────────────────────────────────
          Container(
            color: context.palette.surface,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: _button(
                    label: 'SHARE REDACTED',
                    color: context.palette.accent,
                    textColor: context.palette.onAccent,
                    enabled: !_processing && _redacted.isNotEmpty,
                    onTap: _shareRedacted,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _button(
                    label: 'SHARE ORIGINAL',
                    color: context.palette.surfaceAlt,
                    textColor: context.palette.ink,
                    enabled: true,
                    onTap: _shareOriginal,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('🛡️', style: TextStyle(fontSize: 48)),
          SizedBox(height: 12),
          Text(
            'NOTHING SENSITIVE FOUND',
            style: TextStyle(
              fontFamily: 'Poppins',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: context.palette.ink,
            ),
          ),
          SizedBox(height: 6),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 32),
            child: Text(
              'No matching text was detected on this document for the selected categories.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12,
                color: context.palette.muted,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chip(RedactField field) {
    final p = context.palette;
    final selected = _selected.contains(field);
    return GestureDetector(
      onTap: () => _toggle(field),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? RiptideColors.ocean : p.surfaceAlt,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: selected ? RiptideColors.ice : p.border,
            width: 2,
          ),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: p.shadow,
                    offset: const Offset(2, 2),
                    blurRadius: 0,
                  ),
                ]
              : [],
        ),
        child: Text(
          _label(field),
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: selected ? RiptideColors.ice : p.muted,
            letterSpacing: 1,
          ),
        ),
      ),
    );
  }

  Widget _button({
    required String label,
    required Color color,
    required Color textColor,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final p = context.palette;
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Container(
        height: 48,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? color : p.hairline,
          border: Border.all(color: enabled ? p.border : p.hairline, width: 2),
          borderRadius: BorderRadius.circular(4),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: p.shadow,
                    offset: const Offset(3, 3),
                    blurRadius: 0,
                  ),
                ]
              : [],
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: enabled ? textColor : p.faint,
          ),
        ),
      ),
    );
  }
}
