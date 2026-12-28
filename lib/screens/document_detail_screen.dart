import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/document_parser.dart';
import '../services/embedding_service.dart';
import '../services/vault_analyzer_service.dart';
import '../services/vault_store.dart';
import '../theme/app_theme.dart';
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
  bool _scanning = false;
  String? _rawOcr;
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
    _load();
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

  Future<void> _copy(String key, String rawValue) async {
    final copyText = formatForClipboard(key, rawValue);
    if (copyText.isEmpty) return;

    try {
      await Clipboard.setData(ClipboardData(text: copyText));
      await HapticFeedback.lightImpact();
      if (!mounted) return;
      final isCompactDigits =
          key == 'cardNumber' || key == 'aadhaar' || key == 'cvv';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 4),
            content: Text(
              isCompactDigits
                  ? 'Copied ${_label(key)} (no spaces) — ready to paste'
                  : 'Copied ${_label(key)} — ready to paste',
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

  Future<void> _saveFields(Map<String, dynamic> updatedFields) async {
    final index = VaultStore.indexOfDoc(widget.docId);
    if (index < 0) return;
    final doc = Map<String, dynamic>.from(VaultStore.documents.getAt(index) as Map);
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
                    GestureDetector(
                      onTap: () => Navigator.pop(dialogContext),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        child: Text(
                          'CANCEL',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: p.muted,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () async {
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
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: p.accent,
                          border: Border.all(color: p.highlight, width: 1.5),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'SAVE',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: p.onAccent,
                          ),
                        ),
                      ),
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
            icon: Icon(Icons.delete_outline, color: p.danger),
            onPressed: () {
              widget.onDelete();
              Navigator.pop(context);
            },
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Header Card ──────────────────────────────────────────────
            _PixelCard(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 50,
                          height: 50,
                          decoration: BoxDecoration(
                            color: catColor,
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
                          child: Icon(_iconFor(category), color: onCat, size: 26),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 19,
                                  fontWeight: FontWeight.w700,
                                  color: p.ink,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: catColor,
                                      border: Border.all(
                                        color: p.border,
                                        width: 1,
                                      ),
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                    child: Text(
                                      category.toUpperCase(),
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 10,
                                        fontWeight: FontWeight.w800,
                                        color: onCat,
                                        letterSpacing: 1,
                                      ),
                                    ),
                                  ),
                                  if (ocrDone)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: p.success.withValues(alpha: 0.16),
                                        border: Border.all(
                                          color: p.success,
                                          width: 1,
                                        ),
                                        borderRadius: BorderRadius.circular(3),
                                      ),
                                      child: Text(
                                        '✓ ANALYZED',
                                        style: TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: p.success,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              if (dateLabel.isNotEmpty) ...[
                                const SizedBox(height: 5),
                                Text(
                                  'Added $dateLabel',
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
                  boxShadow: [
                    BoxShadow(
                      color: p.shadow,
                      offset: const Offset(3, 3),
                      blurRadius: 0,
                    ),
                  ],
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
                    GestureDetector(
                      onTap: _showAddFieldSheet,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: p.accent,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: p.highlight, width: 1.5),
                        ),
                        child: Text(
                          '+ ADD FIELD',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: p.onAccent,
                          ),
                        ),
                      ),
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
                      const SizedBox(height: 8),
                      Text(
                        'Tap to copy (spaces removed for card/ID digits). Tap edit icon to fix.',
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
                        final valStr = e.value.toString();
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
                              value: valStr,
                              onCopy: () => _copy(e.key, valStr),
                              onEdit: () => _editFieldDialog(e.key, valStr),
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

            // ── Related documents ────────────────────────────────────────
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

            const SizedBox(height: 20),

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
                    label: 'EDIT TITLE',
                    icon: Icons.edit_outlined,
                    onTap: () => _editTitle(context),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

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
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 15,
                    color: p.ink,
                  ),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: p.surfaceAlt,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.pop(dialogCtx),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        child: Text(
                          'CANCEL',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: p.muted,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () async {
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
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: p.accent,
                          border: Border.all(color: p.highlight, width: 1.5),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'SAVE',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: p.onAccent,
                          ),
                        ),
                      ),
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
              width: 96,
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
