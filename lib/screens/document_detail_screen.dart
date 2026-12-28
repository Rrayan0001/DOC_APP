import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/document_parser.dart';
import '../services/embedding_service.dart';
import '../services/expiry_service.dart';
import '../services/vault_analyzer_service.dart';
import '../services/vault_store.dart';
import '../theme/app_theme.dart';
import '../widgets/pixel_ui.dart';
import 'file_viewer_screen.dart';
import 'redact_preview_screen.dart';

class DocumentDetailScreen extends StatefulWidget {
  const DocumentDetailScreen({
    super.key,
    required this.docId,
    required this.onDelete,
    required this.onRescan,
  });

  final String docId;
  final VoidCallback onDelete;
  final Future<void> Function(String docId) onRescan;

  @override
  State<DocumentDetailScreen> createState() => _DocumentDetailScreenState();
}

class _DocumentDetailScreenState extends State<DocumentDetailScreen> {
  Map<String, dynamic>? _doc;
  Map<String, dynamic> _fields = {};
  List<String> _tags = [];
  bool _pinned = false;
  bool _scanning = false;
  bool _revealSensitive = false;
  String? _rawOcr;
  Timer? _clipboardClearNote;
  List<({Map<String, dynamic> doc, double score})> _related = [];

  static const _editableFieldKeys = <String>[
    'documentType',
    'cardBrand',
    'cardNumber',
    'cvv',
    'expiry',
    'name',
    'aadhaar',
    'pan',
    'passport',
    'dob',
    'issueDate',
    'address',
  ];

  @override
  void initState() {
    super.initState();
    _revealSensitive = !VaultStore.maskSensitive;
    _load();
  }

  @override
  void dispose() {
    _clipboardClearNote?.cancel();
    super.dispose();
  }

  void _load() {
    _doc = VaultStore.docById(widget.docId);
    if (_doc == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context);
      });
      return;
    }
    final raw = _doc!['ocrText'] as String?;
    _rawOcr = raw;
    _pinned = _doc!['pinned'] == true;
    final rawTags = _doc!['tags'];
    _tags = rawTags is List
        ? rawTags.map((e) => e.toString()).where((t) => t.isNotEmpty).toList()
        : [];
    final parsed = _doc!['fields'];
    _fields = parsed is Map
        ? Map<String, dynamic>.from(parsed)
        : (raw != null
              ? DocumentParser.parse(
                  raw,
                  titleHint: _doc!['title']?.toString(),
                )
              : <String, dynamic>{});
    _loadRelated();
  }

  Future<void> _loadRelated() async {
    final doc = _doc;
    if (doc == null) return;
    final related = await EmbeddingService.instance.relatedDocs(
      doc,
      excludeId: widget.docId,
    );
    if (!mounted) return;
    setState(() => _related = related);
  }

  Future<void> _rescan() async {
    setState(() => _scanning = true);
    try {
      await widget.onRescan(widget.docId);
    } finally {
      if (mounted) {
        setState(() {
          _load();
          _scanning = false;
        });
      }
    }
  }

  Future<void> _togglePin() async {
    final index = VaultStore.indexOfDoc(widget.docId);
    if (index < 0) return;
    final doc = Map<String, dynamic>.from(
      VaultStore.documents.getAt(index) as Map,
    );
    final next = !_pinned;
    doc['pinned'] = next;
    await VaultStore.documents.putAt(index, doc);
    if (mounted) setState(() => _pinned = next);
  }

  Future<void> _saveTags(List<String> tags) async {
    final index = VaultStore.indexOfDoc(widget.docId);
    if (index < 0) return;
    final doc = Map<String, dynamic>.from(
      VaultStore.documents.getAt(index) as Map,
    );
    doc['tags'] = tags;
    await VaultStore.documents.putAt(index, doc);
    if (mounted) setState(() => _tags = tags);
  }

  void _addTagDialog() {
    final c = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogCtx) {
        final p = dialogCtx.palette;
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: p.surface,
              border: Border.all(color: p.border, width: 2),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ADD TAG',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: c,
                  autofocus: true,
                  style: TextStyle(color: p.ink),
                  decoration: const InputDecoration(
                    hintText: 'e.g. Primary, Travel, Office',
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogCtx),
                      child: const Text('CANCEL'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () async {
                        final t = c.text.trim();
                        if (t.isNotEmpty && !_tags.contains(t)) {
                          await _saveTags([..._tags, t]);
                        }
                        if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                      },
                      child: const Text('ADD'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _confirmAndDelete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final p = dialogCtx.palette;
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: p.danger, width: 2),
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
                  'DELETE DOCUMENT?',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: p.danger,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'This will permanently remove this document and its encrypted files. This cannot be undone.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    color: p.muted,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogCtx, false),
                      child: const Text('CANCEL'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: p.danger,
                        foregroundColor: RiptideColors.abyss,
                        side: BorderSide(color: p.danger, width: 2),
                      ),
                      onPressed: () => Navigator.pop(dialogCtx, true),
                      child: const Text('DELETE'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
    if (confirm != true) return;
    await _deleteDocById(widget.docId);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _deleteDocById(String id) async {
    final index = VaultStore.indexOfDoc(id);
    if (index < 0) return;
    final doc = VaultStore.documents.getAt(index) as Map;
    final stored = doc['paths'];
    final paths = <String>{
      if (doc['path'] != null) doc['path'].toString(),
      if (stored is List) ...stored.map((e) => e.toString()),
    };
    for (final p in paths) {
      final f = File(p);
      if (await f.exists()) await f.delete();
    }
    await VaultStore.documents.deleteAt(index);
  }

  /// Normalizes a field value for universal pasting across banking, payment,
  /// and KYC apps. Numeric IDs (`cardNumber`, `aadhaar`, `cvv`) strip spaces
  /// and dashes so `digitsOnly` inputs accept them without truncation.
  static String formatForClipboard(String key, String raw) {
    var clean = raw.replaceAll(RegExp(r'[\r\n\t]+'), ' ').trim();
    if (key == 'cardNumber' || key == 'aadhaar' || key == 'cvv') {
      clean = clean.replaceAll(RegExp(r'[\s\-]'), '');
    } else if (key == 'pan' || key == 'passport') {
      clean = clean.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    }
    return clean;
  }

  static String maskValue(String key, String value) {
    if (key == 'cvv') return '•' * value.trim().length.clamp(3, 4);
    if (key == 'cardNumber') {
      final digits = value.replaceAll(RegExp(r'[\s\-]'), '');
      if (digits.length >= 8) {
        final tail = digits.substring(digits.length - 4);
        return '•••• •••• •••• $tail';
      }
    }
    return value;
  }

  Future<void> _copy(String key, String rawValue, {String? customLabel}) async {
    final copyText = formatForClipboard(key, rawValue);
    if (copyText.isEmpty) return;

    try {
      await Clipboard.setData(ClipboardData(text: copyText));
      await HapticFeedback.lightImpact();
      if (!mounted) return;
      final isCompactDigits =
          key == 'cardNumber' || key == 'aadhaar' || key == 'cvv';
      final label = customLabel ?? _label(key);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 4),
            content: Text(
              isCompactDigits
                  ? 'Copied $label (no spaces) — ready to paste'
                  : 'Copied $label — ready to paste',
            ),
            action: SnackBarAction(
              label: 'CLEAR',
              onPressed: () {
                Clipboard.setData(const ClipboardData(text: ''));
              },
            ),
          ),
        );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Copy failed: $e')),
      );
    }
  }

  Future<void> _copyMaskedSummary() async {
    final lines = <String>[];
    final name = _fields['name']?.toString();
    if (name != null && name.isNotEmpty) lines.add('Name: $name');
    final type = _fields['documentType']?.toString();
    if (type != null && type.isNotEmpty) lines.add('Type: $type');
    final aadhaar = _fields['aadhaar']?.toString();
    if (aadhaar != null && aadhaar.length >= 4) {
      final d = aadhaar.replaceAll(RegExp(r'\D'), '');
      if (d.length >= 4) {
        lines.add('Aadhaar: XXXX XXXX ${d.substring(d.length - 4)}');
      }
    }
    final pan = _fields['pan']?.toString();
    if (pan != null && pan.isNotEmpty) lines.add('PAN: $pan');
    final passport = _fields['passport']?.toString();
    if (passport != null && passport.isNotEmpty) lines.add('Passport: $passport');
    final card = _fields['cardNumber']?.toString();
    if (card != null && card.length >= 4) {
      final d = card.replaceAll(RegExp(r'\D'), '');
      if (d.length >= 4) {
        lines.add('Card: XXXX XXXX XXXX ${d.substring(d.length - 4)}');
      }
    }
    final dob = _fields['dob']?.toString();
    if (dob != null && dob.isNotEmpty) lines.add('DOB: $dob');
    final expiry = _fields['expiry']?.toString();
    if (expiry != null && expiry.isNotEmpty) lines.add('Expiry: $expiry');

    if (lines.isEmpty) {
      lines.add(_doc?['title']?.toString() ?? 'Document');
    }
    await _copy('summary', lines.join('\n'), customLabel: 'masked KYC summary');
  }

  Future<void> _saveFields(Map<String, dynamic> updatedFields) async {
    final index = VaultStore.indexOfDoc(widget.docId);
    if (index < 0) return;
    final doc = Map<String, dynamic>.from(
      VaultStore.documents.getAt(index) as Map,
    );
    doc['fields'] = updatedFields;
    final mapped = DocumentParser.categoryForType(
      updatedFields['documentType']?.toString(),
    );
    if (mapped != null) doc['category'] = mapped;
    await VaultStore.documents.putAt(index, doc);
    unawaited(EmbeddingService.instance.embedAndStoreAt(index, doc));
    if (mounted) setState(_load);
  }

  void _editFieldDialog(String key, String currentValue) {
    final c = TextEditingController(text: currentValue);
    showDialog(
      context: context,
      builder: (dialogContext) {
        final p = dialogContext.palette;
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: p.surface,
              border: Border.all(color: p.border, width: 2),
              borderRadius: BorderRadius.circular(4),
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
                  'EDIT ${_label(key).toUpperCase()}',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: c,
                  autofocus: true,
                  keyboardType:
                      (key == 'cvv' || key == 'cardNumber' || key == 'aadhaar')
                      ? TextInputType.number
                      : TextInputType.text,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 15,
                    color: p.ink,
                  ),
                  decoration: InputDecoration(
                    hintText: _label(key),
                    filled: true,
                    fillColor: p.surfaceAlt,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    if (_fields.containsKey(key))
                      GestureDetector(
                        onTap: () async {
                          final next = Map<String, dynamic>.from(_fields)
                            ..remove(key);
                          await _saveFields(next);
                          if (dialogContext.mounted) {
                            Navigator.pop(dialogContext);
                          }
                        },
                        child: Text(
                          'REMOVE',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: p.danger,
                          ),
                        ),
                      ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('CANCEL'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () async {
                        final val = c.text.trim();
                        final next = Map<String, dynamic>.from(_fields);
                        if (val.isEmpty) {
                          next.remove(key);
                        } else {
                          next[key] = val;
                        }
                        await _saveFields(next);
                        if (dialogContext.mounted) {
                          Navigator.pop(dialogContext);
                        }
                      },
                      child: const Text('SAVE'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAddFieldSheet() {
    final missing = _editableFieldKeys
        .where((k) => !_fields.containsKey(k))
        .toList();
    if (missing.isEmpty) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        final p = sheetCtx.palette;
        return Container(
          decoration: BoxDecoration(
            color: p.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
            border: Border(
              top: BorderSide(color: p.border, width: 2),
              left: BorderSide(color: p.border, width: 2),
              right: BorderSide(color: p.border, width: 2),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ADD / FIX FIELD',
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                  letterSpacing: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final k in missing)
                    GestureDetector(
                      onTap: () {
                        Navigator.pop(sheetCtx);
                        _editFieldDialog(k, '');
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: p.surfaceAlt,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: p.border, width: 1.5),
                        ),
                        child: Text(
                          _label(k).toUpperCase(),
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: p.ink,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  List<String> _existingPaths() {
    final doc = _doc!;
    final stored = doc['paths'];
    return <String>{
      if (doc['path'] != null) doc['path'] as String,
      if (stored is List) ...stored.map((e) => e.toString()),
    }.where((p) => p.isNotEmpty && File(p).existsSync()).toList();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final doc = _doc;
    if (doc == null) {
      return const Scaffold(body: SizedBox.shrink());
    }
    final title = (doc['title'] ?? 'Document').toString();
    final category = (doc['category'] ?? 'Other').toString();
    final catColor = RiptideColors.categoryColors[category] ?? p.hairline;
    final onCat = RiptideColors.onCategory(category);
    final files = _existingPaths();
    final hasFile = files.isNotEmpty;
    final ocrDone = (doc['ocrStatus'] ?? '') == 'done';
    final isCard =
        category == 'Cards' ||
        _fields.containsKey('cardNumber') ||
        DocumentParser.isCardType(_fields['documentType']?.toString());
    final expiryInfo = ExpiryService.evaluate(doc);
    final hasSensitive =
        _fields.containsKey('cvv') || _fields.containsKey('cardNumber');
    final dateStr = doc['date']?.toString() ?? '';
    final parsedDate = DateTime.tryParse(dateStr);
    final dateLabel = parsedDate != null
        ? '${parsedDate.day}/${parsedDate.month}/${parsedDate.year}'
        : dateStr;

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
                boxShadow: [
                  BoxShadow(
                    color: p.shadow,
                    offset: const Offset(2, 2),
                    blurRadius: 0,
                  ),
                ],
              ),
              child: Icon(Icons.arrow_back, color: p.ink, size: 18),
            ),
          ),
        ),
        title: Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: p.ink,
          ),
        ),
        actions: [
          IconButton(
            tooltip: _pinned ? 'Unpin document' : 'Pin to top',
            icon: Icon(
              _pinned ? Icons.push_pin : Icons.push_pin_outlined,
              color: _pinned ? p.accent : p.muted,
            ),
            onPressed: _togglePin,
          ),
          if (_scanning)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: p.accent,
                ),
              ),
            )
          else
            IconButton(
              icon: Icon(Icons.refresh, color: p.ink),
              tooltip: 'Re-analyze & scan',
              onPressed: _rescan,
            ),
          IconButton(
            tooltip: 'Delete document',
            icon: Icon(Icons.delete_outline, color: p.danger),
            onPressed: _confirmAndDelete,
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Virtual Riptide Card Preview (when viewing a card) ───────
            if (isCard) ...[
              _VirtualRiptideCard(
                title: title,
                fields: _fields,
                revealed: _revealSensitive,
                onToggleReveal: () =>
                    setState(() => _revealSensitive = !_revealSensitive),
                onCopyNumber: _fields['cardNumber'] != null
                    ? () => _copy(
                        'cardNumber',
                        _fields['cardNumber'].toString(),
                      )
                    : null,
                onCopyCvv: _fields['cvv'] != null
                    ? () => _copy('cvv', _fields['cvv'].toString())
                    : null,
              ),
              const SizedBox(height: 14),
            ],

            // ── Header Card ──────────────────────────────────────────────
            _PixelCard(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: catColor,
                            border: Border.all(color: p.border, width: 2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Icon(_iconFor(category), color: onCat, size: 24),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: p.ink,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  _badge(category.toUpperCase(), catColor, onCat, p.border),
                                  if (ocrDone)
                                    _badge(
                                      '✓ ANALYZED',
                                      p.success.withValues(alpha: 0.16),
                                      p.success,
                                      p.success,
                                    ),
                                  if (expiryInfo.state == ExpiryState.expired ||
                                      expiryInfo.state ==
                                          ExpiryState.expiringSoon)
                                    _badge(
                                      expiryInfo.badgeLabel,
                                      p.danger.withValues(alpha: 0.18),
                                      p.danger,
                                      p.danger,
                                    ),
                                ],
                              ),
                              if (dateLabel.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  'Added $dateLabel • ${files.length} file${files.length == 1 ? '' : 's'}',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 11,
                                    color: p.faint,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Custom tags row
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final tag in _tags)
                          GestureDetector(
                            onTap: () => _saveTags(
                              _tags.where((t) => t != tag).toList(),
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: p.surfaceAlt,
                                borderRadius: BorderRadius.circular(3),
                                border: Border.all(color: p.border, width: 1),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    '#$tag',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: p.accent,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(Icons.close, size: 11, color: p.faint),
                                ],
                              ),
                            ),
                          ),
                        GestureDetector(
                          onTap: _addTagDialog,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.transparent,
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(color: p.muted, width: 1),
                            ),
                            child: Text(
                              '+ TAG',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: p.muted,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 14),

            // ── Fields Card ──────────────────────────────────────────────
            if (_fields.isEmpty)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: p.surfaceAlt,
                  border: Border.all(color: p.accent, width: 2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'NO DATA EXTRACTED',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: p.ink,
                        letterSpacing: 1,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _rawOcr == null
                          ? 'Tap the refresh icon to scan, or add fields manually below.'
                          : 'No structured fields matched. Tap + ADD FIELD to enter card/ID details.',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: p.muted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _showAddFieldSheet,
                      child: const Text('+ ADD FIELD'),
                    ),
                  ],
                ),
              )
            else
              _PixelCard(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            'EXTRACTED INFO',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: p.accent,
                              letterSpacing: 1.8,
                            ),
                          ),
                          const Spacer(),
                          if (hasSensitive)
                            GestureDetector(
                              onTap: () => setState(
                                () => _revealSensitive = !_revealSensitive,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: Icon(
                                  _revealSensitive
                                      ? Icons.visibility_off_outlined
                                      : Icons.visibility_outlined,
                                  size: 18,
                                  color: p.accent,
                                ),
                              ),
                            ),
                          GestureDetector(
                            onTap: _showAddFieldSheet,
                            child: Text(
                              '+ ADD',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: p.muted,
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Tap to copy (digits copied without spaces). Tap pencil to edit.',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10.5,
                          color: p.faint,
                        ),
                      ),
                      const SizedBox(height: 10),
                      ..._fields.entries.toList().asMap().entries.map((entry) {
                        final idx = entry.key;
                        final e = entry.value;
                        final rawVal = e.value.toString();
                        final displayVal =
                            (!_revealSensitive &&
                                (e.key == 'cvv' || e.key == 'cardNumber'))
                            ? maskValue(e.key, rawVal)
                            : rawVal;
                        return Column(
                          children: [
                            if (idx > 0)
                              Divider(
                                height: 1,
                                thickness: 1,
                                color: p.hairline,
                              ),
                            _FieldRow(
                              label: _label(e.key),
                              value: displayVal,
                              onCopy: () => _copy(e.key, rawVal),
                              onEdit: () => _editFieldDialog(e.key, rawVal),
                            ),
                          ],
                        );
                      }),
                    ],
                  ),
                ),
              ),

            if (_rawOcr != null && _rawOcr!.isNotEmpty) ...[
              const SizedBox(height: 14),
              _PixelCard(
                child: Theme(
                  data: Theme.of(
                    context,
                  ).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 4,
                    ),
                    title: Text(
                      'RAW OCR TEXT',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: p.muted,
                        letterSpacing: 1.8,
                      ),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 0, 18, 16),
                        child: SelectableText(
                          _rawOcr!,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            color: p.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            if (_related.isNotEmpty) ...[
              const SizedBox(height: 14),
              _PixelCard(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'RELATED DOCUMENTS',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: p.accent,
                          letterSpacing: 1.8,
                        ),
                      ),
                      const SizedBox(height: 8),
                      for (final hit in _related)
                        InkWell(
                          onTap: () {
                            final relId = (hit.doc['id'] ?? '').toString();
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => DocumentDetailScreen(
                                  docId: relId,
                                  onDelete: () => _deleteDocById(relId),
                                  onRescan: (_) async {
                                    await VaultAnalyzerService.instance
                                        .analyzeAll(rescanAllImages: false);
                                  },
                                ),
                              ),
                            ).then((_) {
                              if (mounted) setState(_load);
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: p.accent,
                                    border: Border.all(
                                      color: p.border,
                                      width: 1.5,
                                    ),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                  child: Icon(
                                    Icons.description_outlined,
                                    size: 16,
                                    color: p.onAccent,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    (hit.doc['title'] ?? 'Untitled').toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: p.ink,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${(hit.score * 100).round()}%',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: p.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 18),

            // ── VIEW FILE ────────────────────────────────────────────────
            GestureDetector(
              onTap: hasFile
                  ? () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            FileViewerScreen(title: title, paths: files),
                      ),
                    )
                  : null,
              child: Container(
                height: 50,
                decoration: BoxDecoration(
                  color: hasFile ? p.accent : p.hairline,
                  border: Border.all(
                    color: hasFile ? p.highlight : p.border,
                    width: 2,
                  ),
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: hasFile
                      ? [
                          BoxShadow(
                            color: p.shadow,
                            offset: const Offset(3, 3),
                            blurRadius: 0,
                          ),
                        ]
                      : [],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.visibility_outlined,
                      color: hasFile ? p.onAccent : p.faint,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'VIEW FILE',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: hasFile ? p.onAccent : p.faint,
                        letterSpacing: 1,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 10),

            Row(
              children: [
                Expanded(
                  child: _OutlineButton(
                    label: 'REDACT & SHARE',
                    icon: Icons.share_outlined,
                    onTap: hasFile
                        ? () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => RedactPreviewScreen(
                                title: title,
                                paths: files,
                                knownFields: _fields,
                              ),
                            ),
                          )
                        : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _OutlineButton(
                    label: 'MASKED COPY',
                    icon: Icons.assignment_outlined,
                    onTap: _copyMaskedSummary,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            _OutlineButton(
              label: 'EDIT TITLE',
              icon: Icons.edit_outlined,
              onTap: () => _editTitle(context),
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  Widget _badge(String text, Color bg, Color fg, Color border) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      border: Border.all(color: border, width: 1),
      borderRadius: BorderRadius.circular(3),
    ),
    child: Text(
      text,
      style: TextStyle(
        fontFamily: 'Inter',
        fontSize: 9.5,
        fontWeight: FontWeight.w800,
        color: fg,
        letterSpacing: 0.9,
      ),
    ),
  );

  void _editTitle(BuildContext context) {
    final doc = _doc!;
    final c = TextEditingController(text: doc['title']?.toString());
    showDialog(
      context: context,
      builder: (dialogCtx) {
        final p = dialogCtx.palette;
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: p.surface,
              border: Border.all(color: p.border, width: 2),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'EDIT TITLE',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: p.ink,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: c,
                  autofocus: true,
                  style: TextStyle(color: p.ink),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: p.surfaceAlt,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogCtx),
                      child: const Text('CANCEL'),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      onPressed: () async {
                        final newTitle = c.text.trim();
                        if (newTitle.isEmpty) return;
                        doc['title'] = newTitle;
                        final index = VaultStore.indexOfDoc(widget.docId);
                        if (index >= 0) {
                          await VaultStore.documents.putAt(index, doc);
                          unawaited(
                            EmbeddingService.instance.embedAndStoreAt(
                              index,
                              doc,
                            ),
                          );
                        }
                        if (dialogCtx.mounted) Navigator.pop(dialogCtx);
                        if (mounted) setState(() {});
                      },
                      child: const Text('SAVE'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _label(String key) {
    const map = {
      'name': 'Name',
      'dob': 'Date of Birth',
      'issueDate': 'Issued',
      'expiry': 'Expiry',
      'address': 'Address',
      'pan': 'PAN Number',
      'aadhaar': 'Aadhaar Number',
      'passport': 'Passport Number',
      'documentType': 'Document Type',
      'cardNumber': 'Card Number',
      'cardBrand': 'Card Brand',
      'cvv': 'CVV',
    };
    return map[key] ?? key;
  }

  IconData _iconFor(String category) {
    switch (category) {
      case 'Cards':
        return Icons.credit_card_outlined;
      case 'ID':
        return Icons.badge_outlined;
      case 'Tax':
        return Icons.receipt_long_outlined;
      case 'Education':
        return Icons.school_outlined;
      case 'Vehicle':
        return Icons.directions_car_outlined;
      default:
        return Icons.description_outlined;
    }
  }
}

/// Riptide pixel-art virtual card display with reveal toggle & quick copy.
class _VirtualRiptideCard extends StatelessWidget {
  const _VirtualRiptideCard({
    required this.title,
    required this.fields,
    required this.revealed,
    required this.onToggleReveal,
    this.onCopyNumber,
    this.onCopyCvv,
  });

  final String title;
  final Map<String, dynamic> fields;
  final bool revealed;
  final VoidCallback onToggleReveal;
  final VoidCallback? onCopyNumber;
  final VoidCallback? onCopyCvv;

  @override
  Widget build(BuildContext context) {
    final rawNumber = fields['cardNumber']?.toString() ?? '';
    final displayNumber = rawNumber.isEmpty
        ? 'NO NUMBER EXTRACTED'
        : (revealed
              ? rawNumber
              : _DocumentDetailScreenState.maskValue('cardNumber', rawNumber));
    final brand = (fields['cardBrand'] ?? 'CARD').toString().toUpperCase();
    final holder = (fields['name'] ?? title).toString().toUpperCase();
    final expiry = (fields['expiry'] ?? '--/--').toString();
    final rawCvv = fields['cvv']?.toString() ?? '';
    final displayCvv = rawCvv.isEmpty
        ? '---'
        : (revealed ? rawCvv : _DocumentDetailScreenState.maskValue('cvv', rawCvv));

    return PixelDitherBanner(
      pixelSize: 4,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  brand,
                  style: const TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: RiptideColors.ice,
                    letterSpacing: 2,
                  ),
                ),
                const Spacer(),
                GestureDetector(
                  onTap: onToggleReveal,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: RiptideColors.abyss.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(
                        color: RiptideColors.ice.withValues(alpha: 0.5),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          revealed
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          size: 13,
                          color: RiptideColors.ice,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          revealed ? 'HIDE' : 'SHOW',
                          style: const TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.w800,
                            color: RiptideColors.ice,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            GestureDetector(
              onTap: onCopyNumber,
              child: Text(
                displayNumber,
                style: const TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: RiptideColors.ice,
                  letterSpacing: 1.8,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'HOLDER',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w700,
                          color: RiptideColors.ice.withValues(alpha: 0.65),
                          letterSpacing: 1.2,
                        ),
                      ),
                      Text(
                        holder,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: RiptideColors.ice,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'EXP',
                      style: TextStyle(
                        fontSize: 8.5,
                        fontWeight: FontWeight.w700,
                        color: RiptideColors.ice.withValues(alpha: 0.65),
                        letterSpacing: 1.2,
                      ),
                    ),
                    Text(
                      expiry,
                      style: const TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: RiptideColors.ice,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 14),
                GestureDetector(
                  onTap: onCopyCvv,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: RiptideColors.abyss.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: RiptideColors.sky),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'CVV',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.w700,
                            color: RiptideColors.ice.withValues(alpha: 0.72),
                            letterSpacing: 1,
                          ),
                        ),
                        Text(
                          displayCvv,
                          style: const TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: RiptideColors.ice,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PixelCard extends StatelessWidget {
  const _PixelCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        border: Border.all(color: p.border, width: 2),
        borderRadius: BorderRadius.circular(4),
        boxShadow: [
          BoxShadow(
            color: p.shadow,
            offset: const Offset(3, 3),
            blurRadius: 0,
          ),
        ],
      ),
      child: child,
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.label,
    required this.value,
    required this.onCopy,
    required this.onEdit,
  });

  final String label;
  final String value;
  final VoidCallback onCopy;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return InkWell(
      onTap: onCopy,
      borderRadius: BorderRadius.circular(3),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 92,
              child: Text(
                label.toUpperCase(),
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: p.faint,
                  letterSpacing: 0.9,
                ),
              ),
            ),
            Expanded(
              child: SelectableText(
                value,
                onTap: onCopy,
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: p.ink,
                ),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: onEdit,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: p.surfaceAlt,
                  border: Border.all(color: p.border, width: 1.2),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Icon(Icons.edit_outlined, size: 13, color: p.muted),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: onCopy,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  color: p.accent,
                  border: Border.all(color: p.highlight, width: 1.2),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: Icon(Icons.copy_outlined, size: 13, color: p.onAccent),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OutlineButton extends StatelessWidget {
  const _OutlineButton({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onTap != null;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          color: p.surface,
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
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: enabled ? p.ink : p.faint, size: 17),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: enabled ? p.ink : p.faint,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
