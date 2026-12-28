import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_document_scanner/google_mlkit_document_scanner.dart';
import 'package:path_provider/path_provider.dart';

import '../screens/document_detail_screen.dart';
import '../services/document_parser.dart';
import '../services/embedding_service.dart';
import '../services/expiry_service.dart';
import '../services/file_crypto_service.dart';
import '../services/image_quality_service.dart';
import '../services/ocr_service.dart';
import '../services/vault_analyzer_service.dart';
import '../services/vault_store.dart';
import '../theme/app_theme.dart';
import 'home_screen.dart' show DashboardHeader;
import 'settings_screen.dart';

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

class DocumentsScreen extends StatefulWidget {
  const DocumentsScreen({super.key});

  @override
  State<DocumentsScreen> createState() => _DocumentsScreenState();
}

class _DocumentsScreenState extends State<DocumentsScreen> {
  final box = VaultStore.documents;
  final categories = const [
    'Cards',
    'ID',
    'Tax',
    'Education',
    'Vehicle',
    'Other',
  ];
  final TextEditingController _searchController = TextEditingController();
  String selectedCategory = 'All';
  String searchQuery = '';
  bool _onlyExpiring = false;
  bool _scanning = false;
  Timer? _semDebounce;
  List<({Map<String, dynamic> doc, int index, double score})> _semHits = [];

  @override
  void initState() {
    super.initState();
    VaultAnalyzerService.instance.progress.addListener(_onAnalyzerUpdate);
  }

  @override
  void dispose() {
    VaultAnalyzerService.instance.progress.removeListener(_onAnalyzerUpdate);
    _semDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onAnalyzerUpdate() {
    if (!mounted) return;
    if (!VaultAnalyzerService.instance.progress.value.running) {
      setState(() {});
    }
  }

  // ─── Analyzer triggers ─────────────────────────────────────────────────────

  Future<void> _runAnalyzer({bool rescanAllImages = false}) async {
    final report = await VaultAnalyzerService.instance.analyzeAll(
      rescanMissingOcr: true,
      rescanAllImages: rescanAllImages,
    );
    if (!mounted) return;
    setState(() {});
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(report.summary)));
  }

  void _showAnalyzerSheet() {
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
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'INTERNAL ANALYZER',
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                  letterSpacing: 1.8,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Audits every document offline to fix misclassified cards, strip bank names from Holder Name, recover CVV/expiry, and refresh categories.',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  color: p.muted,
                ),
              ),
              const SizedBox(height: 16),
              _sheetOption(
                icon: Icons.auto_fix_high_outlined,
                label: 'Quick Fix All (re-parse & fix cards)',
                bg: p.accent,
                fg: p.onAccent,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _runAnalyzer(rescanAllImages: false);
                },
              ),
              const SizedBox(height: 10),
              _sheetOption(
                icon: Icons.document_scanner_outlined,
                label: 'Deep Rescan (re-OCR every image)',
                bg: p.surfaceAlt,
                fg: p.ink,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _runAnalyzer(rescanAllImages: true);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _toggleAutoDaily() {
    final svc = VaultAnalyzerService.instance;
    final next = !svc.autoDailyEnabled;
    svc.autoDailyEnabled = next;
    setState(() {});
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            next
                ? 'Daily auto-analysis enabled (every 24h)'
                : 'Daily auto-analysis paused',
          ),
        ),
      );
  }

  // ─── Document CRUD & Encrypted Storage ─────────────────────────────────────

  Future<Map<String, String>?> askDetails(
    String fileName, {
    String? defaultCategory,
  }) async {
    final titleController = TextEditingController(text: fileName);
    final lower = fileName.toLowerCase();
    var category =
        defaultCategory ??
        ((lower.contains('card') ||
                lower.contains('sbi') ||
                lower.contains('hdfc') ||
                lower.contains('icici') ||
                lower.contains('visa') ||
                lower.contains('master'))
            ? 'Cards'
            : 'ID');

    return showDialog<Map<String, String>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final p = context.palette;
          return Dialog(
            backgroundColor: Colors.transparent,
            child: Container(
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
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'DOCUMENT DETAILS',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: p.ink,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: titleController,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 14,
                      color: p.ink,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Title',
                      filled: true,
                      fillColor: p.surfaceAlt,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: p.surfaceAlt,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: p.border, width: 2),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: category,
                        isExpanded: true,
                        dropdownColor: p.surface,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          color: p.ink,
                        ),
                        items: categories
                            .map(
                              (c) => DropdownMenuItem(value: c, child: Text(c)),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            setDialogState(() => category = value);
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _dialogButton(
                          label: 'CANCEL',
                          color: p.surfaceAlt,
                          textColor: p.ink,
                          onTap: () => Navigator.pop(context),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _dialogButton(
                          label: 'SAVE',
                          color: p.accent,
                          textColor: p.onAccent,
                          onTap: () {
                            Navigator.pop(context, {
                              'title': titleController.text.trim().isEmpty
                                  ? fileName
                                  : titleController.text.trim(),
                              'category': category,
                            });
                          },
                        ),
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

  Future<bool> _qualityGate(List<String> paths) async {
    if (!OcrService.isSupported) return true;
    final imagePath = paths
        .where((p) => !p.toLowerCase().endsWith('.pdf'))
        .firstOrNull;
    if (imagePath == null) return true;
    final quality = await ImageQualityService.analyze(imagePath);
    if (!quality.decodable || quality.ok) return true;
    if (!mounted) return true;
    final proceed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) {
        final p = dialogCtx.palette;
        return Dialog(
          backgroundColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: p.surface,
              border: Border.all(color: p.danger, width: 2),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  quality.issue!.toUpperCase(),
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
                  'Text extraction may miss card numbers or CVV. Retake for best accuracy.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 13,
                    color: p.muted,
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _dialogButton(
                        label: 'REDO',
                        color: p.danger,
                        textColor: RiptideColors.abyss,
                        onTap: () => Navigator.pop(dialogCtx, false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _dialogButton(
                        label: 'USE ANYWAY',
                        color: p.accent,
                        textColor: p.onAccent,
                        onTap: () => Navigator.pop(dialogCtx, true),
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
    return proceed ?? true;
  }

  Widget _dialogButton({
    required String label,
    required Color color,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    final p = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          border: Border.all(color: p.border, width: 2),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: textColor,
            letterSpacing: 0.8,
          ),
        ),
      ),
    );
  }

  /// Guided **Front + Back** card capture so OCR reliably reads both the card
  /// number/name/expiry and the back-side CVV together.
  Future<void> addCardFrontBack() async {
    String? frontPath;
    String? backPath;

    final saved = await showDialog<bool>(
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
                    'ADD CARD (FRONT + BACK)',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: p.ink,
                      letterSpacing: 1,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Pick both sides so the parser captures Card Number, Expiry, Name, AND back-side CVV together.',
                    style: TextStyle(fontSize: 12, color: p.muted),
                  ),
                  const SizedBox(height: 16),
                  _slotButton(
                    ctx,
                    label: frontPath == null
                        ? '1. PICK FRONT PHOTO'
                        : '✓ FRONT: ${frontPath!.split('/').last}',
                    done: frontPath != null,
                    onTap: () async {
                      VaultStore.suspendAutoLock = true;
                      try {
                        final res = await FilePicker.pickFiles();
                        if (res.isNotEmpty && res.first.path != null) {
                          setDialogState(() => frontPath = res.first.path);
                        }
                      } finally {
                        VaultStore.suspendAutoLock = false;
                      }
                    },
                  ),
                  const SizedBox(height: 10),
                  _slotButton(
                    ctx,
                    label: backPath == null
                        ? '2. PICK BACK PHOTO (CVV)'
                        : '✓ BACK: ${backPath!.split('/').last}',
                    done: backPath != null,
                    onTap: () async {
                      VaultStore.suspendAutoLock = true;
                      try {
                        final res = await FilePicker.pickFiles();
                        if (res.isNotEmpty && res.first.path != null) {
                          setDialogState(() => backPath = res.first.path);
                        }
                      } finally {
                        VaultStore.suspendAutoLock = false;
                      }
                    },
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('CANCEL'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: (frontPath == null && backPath == null)
                            ? null
                            : () => Navigator.pop(ctx, true),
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

    if (saved != true) return;
    final picked = [
      if (frontPath != null) frontPath!,
      if (backPath != null) backPath!,
    ];
    if (picked.isEmpty) return;

    final proceed = await _qualityGate(picked);
    if (!proceed) return;

    final details = await askDetails('Credit Card', defaultCategory: 'Cards');
    if (details == null) return;

    final folder = await getApplicationDocumentsDirectory();
    final storedPaths = <String>[];
    for (var i = 0; i < picked.length; i++) {
      final src = picked[i];
      final name = src.split('/').last;
      final encTarget =
          '${folder.path}/${DateTime.now().millisecondsSinceEpoch}_${i}_$name.enc';
      await FileCryptoService.copyEncrypted(src, encTarget);
      storedPaths.add(encTarget);
    }

    final id = VaultStore.newId();
    await box.add({
      'id': id,
      'title': details['title'],
      'category': details['category'],
      'path': storedPaths.first,
      'paths': storedPaths,
      'date': DateTime.now().toIso8601String(),
      'ocrStatus': 'pending',
    });

    if (mounted) setState(() {});
    _runOcrById(id, storedPaths);
  }

  Widget _slotButton(
    BuildContext context, {
    required String label,
    required bool done,
    required VoidCallback onTap,
  }) {
    final p = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: BoxDecoration(
          color: done ? p.success.withValues(alpha: 0.14) : p.surfaceAlt,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: done ? p.success : p.border,
            width: 1.8,
          ),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: done ? p.success : p.ink,
          ),
        ),
      ),
    );
  }

  Future<void> addDocument() async {
    VaultStore.suspendAutoLock = true;
    try {
      final result = await FilePicker.pickFiles();
      if (result.isEmpty) return;
      final files = result.where((f) => f.path != null).toList();
      if (files.isEmpty) return;

      final pickedPaths = files.map((f) => f.path!).toList();
      final proceed = await _qualityGate(pickedPaths);
      if (!proceed) return;

      final details = await askDetails(files.first.name);
      if (details == null) return;

      final folder = await getApplicationDocumentsDirectory();
      final paths = <String>[];
      for (var i = 0; i < files.length; i++) {
        final f = files[i];
        final newPath =
            '${folder.path}/${DateTime.now().millisecondsSinceEpoch}_${i}_${f.name}.enc';
        await FileCryptoService.copyEncrypted(f.path!, newPath);
        paths.add(newPath);
      }

      final id = VaultStore.newId();
      await box.add({
        'id': id,
        'title': details['title'],
        'category': details['category'],
        'path': paths.first,
        'paths': paths,
        'date': DateTime.now().toIso8601String(),
        'ocrStatus': 'pending',
      });

      if (mounted) setState(() {});
      _runOcrById(id, paths);
    } finally {
      VaultStore.suspendAutoLock = false;
    }
  }

  Future<void> scanDocument() async {
    if (!OcrService.isSupported) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Camera scan is only available on mobile'),
          ),
        );
      }
      return;
    }
    VaultStore.suspendAutoLock = true;
    try {
      final options = DocumentScannerOptions(
        documentFormats: {DocumentFormat.pdf, DocumentFormat.jpeg},
        mode: ScannerMode.full,
        pageLimit: 4,
        isGalleryImport: true,
      );
      final scanner = DocumentScanner(options: options);
      final res = await scanner.scanDocument();
      await scanner.close();

      final folder = await getApplicationDocumentsDirectory();
      final sources = <String>[];
      if (res.pdf?.uri != null && File(res.pdf!.uri).existsSync()) {
        sources.add(res.pdf!.uri);
      } else if (res.images != null) {
        sources.addAll(res.images!);
      }
      if (sources.isEmpty) return;

      final proceed = await _qualityGate(sources);
      if (!proceed) {
        await scanDocument();
        return;
      }

      final details = await askDetails('Scanned document');
      if (details == null) return;

      final paths = <String>[];
      for (var i = 0; i < sources.length; i++) {
        final src = sources[i];
        if (!File(src).existsSync()) continue;
        final name = src.split('/').last;
        final encPath =
            '${folder.path}/${DateTime.now().millisecondsSinceEpoch}_${i}_$name.enc';
        await FileCryptoService.copyEncrypted(src, encPath);
        paths.add(encPath);
      }
      if (paths.isEmpty) return;

      final id = VaultStore.newId();
      await box.add({
        'id': id,
        'title': details['title'],
        'category': details['category'],
        'path': paths.first,
        'paths': paths,
        'date': DateTime.now().toIso8601String(),
        'ocrStatus': 'pending',
      });
      if (mounted) setState(() {});
      _runOcrById(id, paths);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Scan failed: $e')),
        );
      }
    } finally {
      VaultStore.suspendAutoLock = false;
    }
  }

  Future<void> _runOcrById(String id, List<String> paths) async {
    if (!OcrService.isSupported) {
      final index = VaultStore.indexOfDoc(id);
      if (index >= 0) {
        final doc = Map<String, dynamic>.from(box.getAt(index) as Map);
        doc['ocrStatus'] = 'none';
        await box.putAt(index, doc);
      }
      if (mounted) setState(() {});
      return;
    }
    if (mounted) setState(() => _scanning = true);
    try {
      final buffer = <String>[];
      for (final p in paths) {
        final t = await OcrService.extractText(p);
        if (t != null && t.trim().isNotEmpty) buffer.add(t.trim());
      }
      final text = buffer.isEmpty ? null : buffer.join('\n');

      final index = VaultStore.indexOfDoc(id);
      if (index < 0) return;

      final doc = Map<String, dynamic>.from(box.getAt(index) as Map);
      final title = doc['title']?.toString();
      final fields = text == null
          ? <String, dynamic>{}
          : DocumentParser.parse(text, titleHint: title);

      doc['ocrText'] = text;
      doc['fields'] = fields;
      doc['ocrStatus'] = text == null ? 'none' : 'done';
      doc['lastAnalyzed'] = DateTime.now().toIso8601String();

      final mapped = DocumentParser.categoryForType(
        fields['documentType']?.toString(),
      );
      if (mapped != null) {
        doc['category'] = mapped;
      } else if (EmbeddingService.instance.isReady &&
          !fields.containsKey('documentType')) {
        final suggested = await EmbeddingService.instance.suggestCategory(doc);
        if (suggested != null) doc['category'] = suggested;
      }

      final freshIdx = VaultStore.indexOfDoc(id);
      if (freshIdx >= 0) {
        await box.putAt(freshIdx, doc);
        await EmbeddingService.instance.embedAndStoreAt(freshIdx, doc);
      }
      if (mounted) setState(() {});
    } catch (e) {
      debugPrint('OCR failed: $e');
      final index = VaultStore.indexOfDoc(id);
      if (index >= 0) {
        final doc = Map<String, dynamic>.from(box.getAt(index) as Map);
        doc['ocrStatus'] = 'failed';
        await box.putAt(index, doc);
      }
      if (mounted) setState(() {});
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> deleteDocumentById(String id) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete document?'),
        content: const Text(
          'Do you want to delete this file? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('NO'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('YES'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    final index = VaultStore.indexOfDoc(id);
    if (index < 0) return;
    final doc = box.getAt(index) as Map;
    final stored = doc['paths'];
    final paths = <String>[
      if (doc['path'] != null) doc['path'].toString(),
      if (stored is List) ...stored.map((e) => e.toString()),
    ];
    for (final p in paths.toSet()) {
      final file = File(p);
      if (await file.exists()) await file.delete();
    }
    await box.deleteAt(index);
    if (mounted) setState(() {});
  }

  Future<void> _rescanById(String id) async {
    final index = VaultStore.indexOfDoc(id);
    if (index < 0) return;
    final doc = box.getAt(index) as Map;
    final stored = doc['paths'];
    final paths = <String>[
      doc['path'] as String,
      if (stored is List) ...stored.map((e) => e.toString()),
    ];
    await _runOcrById(id, paths);
  }

  List<Map<String, dynamic>> get _docs {
    final out = <Map<String, dynamic>>[];
    for (var i = 0; i < box.length; i++) {
      final doc = Map<String, dynamic>.from(box.getAt(i) as Map);
      doc['_idx'] = i;
      out.add(doc);
    }
    // Pinned documents always float to the top.
    out.sort((a, b) {
      final ap = a['pinned'] == true ? 1 : 0;
      final bp = b['pinned'] == true ? 1 : 0;
      if (ap != bp) return bp.compareTo(ap);
      final ad = a['date']?.toString() ?? '';
      final bd = b['date']?.toString() ?? '';
      return bd.compareTo(ad);
    });
    return out;
  }

  List<Map<String, dynamic>> get _filtered {
    var docs = _docs;
    if (_onlyExpiring) {
      docs = docs.where((d) {
        final st = ExpiryService.evaluate(d).state;
        return st == ExpiryState.expired || st == ExpiryState.expiringSoon;
      }).toList();
    }
    if (selectedCategory != 'All') {
      docs = docs
          .where(
            (d) => (d['category'] ?? 'Other').toString() == selectedCategory,
          )
          .toList();
    }
    final q = searchQuery.trim().toLowerCase();
    if (q.isEmpty) return docs;

    final keyword = docs.where((d) => _matchesQuery(d, q)).toList();
    final keywordIndexes = keyword.map((d) => d['_idx'] as int).toSet();
    final semExtras = <Map<String, dynamic>>[];
    for (final hit in _semHits) {
      if (keywordIndexes.contains(hit.index)) continue;
      if (selectedCategory != 'All' &&
          (hit.doc['category'] ?? 'Other').toString() != selectedCategory) {
        continue;
      }
      final d = Map<String, dynamic>.from(hit.doc);
      d['_idx'] = hit.index;
      d['_sem'] = true;
      semExtras.add(d);
    }
    return [...keyword, ...semExtras];
  }

  bool _matchesQuery(Map<String, dynamic> doc, String q) {
    if ((doc['title'] ?? '').toString().toLowerCase().contains(q)) return true;
    if ((doc['category'] ?? '').toString().toLowerCase().contains(q)) {
      return true;
    }
    if ((doc['ocrText'] ?? '').toString().toLowerCase().contains(q)) {
      return true;
    }
    final tags = doc['tags'];
    if (tags is List) {
      for (final t in tags) {
        if (t.toString().toLowerCase().contains(q)) return true;
      }
    }
    final fields = doc['fields'];
    if (fields is Map) {
      for (final value in fields.values) {
        if (value.toString().toLowerCase().contains(q)) return true;
      }
    }
    return false;
  }

  // ─── Semantic search ───────────────────────────────────────────────────────

  void _onSearchChanged(String value) {
    setState(() => searchQuery = value);
    _semDebounce?.cancel();
    if (value.trim().length < 2) {
      if (_semHits.isNotEmpty) setState(() => _semHits = []);
      return;
    }
    _semDebounce = Timer(const Duration(milliseconds: 400), _runSemanticSearch);
  }

  void _clearSearch() {
    _semDebounce?.cancel();
    _searchController.clear();
    setState(() {
      searchQuery = '';
      _semHits = [];
    });
  }

  Future<void> _runSemanticSearch() async {
    final q = searchQuery.trim();
    if (q.length < 2) return;
    final service = EmbeddingService.instance;
    if (service.status == EmbeddingStatus.undecided) {
      final enabled = await _askSmartSearchOptIn();
      if (!enabled || !service.isReady) return;
    }
    if (!service.isReady) return;
    final hits = await service.searchDocs(q);
    if (mounted) setState(() => _semHits = hits);
  }

  Future<bool> _askSmartSearchOptIn() async {
    final result = await showDialog<bool>(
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
                  'ENABLE SMART SEARCH?',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Search your vault by meaning, not just keywords.\n\nDownloads a ~23 MB AI model once, then runs 100% offline on this device — no API keys, nothing leaves your phone.',
                  style: TextStyle(fontSize: 13, color: p.muted),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    Expanded(
                      child: _dialogButton(
                        label: 'NOT NOW',
                        color: p.surfaceAlt,
                        textColor: p.ink,
                        onTap: () => Navigator.pop(dialogCtx, false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _dialogButton(
                        label: 'ENABLE',
                        color: p.accent,
                        textColor: p.onAccent,
                        onTap: () => Navigator.pop(dialogCtx, true),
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
    if (result != true) {
      EmbeddingService.instance.decline();
      return false;
    }
    return _initializeEmbeddings();
  }

  Future<bool> _initializeEmbeddings() async {
    var progress = 0.0;
    var label = 'Preparing…';
    StateSetter? updateDialog;
    BuildContext? dialogCtx;
    var dialogAlive = true;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          dialogCtx = ctx;
          updateDialog = setDialogState;
          final p = ctx.palette;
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
                    'SMART SEARCH',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(2),
                    child: LinearProgressIndicator(
                      value: progress > 0 ? progress : null,
                      minHeight: 8,
                      backgroundColor: p.hairline,
                      valueColor: AlwaysStoppedAnimation(p.accent),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(label, style: TextStyle(fontSize: 12, color: p.muted)),
                ],
              ),
            ),
          );
        },
      ),
    );

    final ok = await EmbeddingService.instance.ensureInitialized(
      onProgress: (received, total) {
        if (!dialogAlive || total <= 0 || updateDialog == null) return;
        updateDialog!(() {
          progress = received / total;
          label =
              'Downloading model… ${(received / 1048576).round()} / ${(total / 1048576).round()} MB';
        });
      },
    );

    dialogAlive = false;
    if (dialogCtx != null && dialogCtx!.mounted) {
      Navigator.of(dialogCtx!).pop();
    }
    if (!ok) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Smart search unavailable — using keyword search'),
          ),
        );
      }
      return false;
    }
    await EmbeddingService.instance.backfill();
    return true;
  }

  DateTime? get _lastAdded {
    final dates = _docs
        .map((d) => DateTime.tryParse(d['date']?.toString() ?? ''))
        .whereType<DateTime>()
        .toList();
    if (dates.isEmpty) return null;
    dates.sort();
    return dates.last;
  }

  ({List<double> values, int highlight}) _categoryBars(
    List<Map<String, dynamic>> docs,
  ) {
    final counts = [
      for (final c in categories)
        docs.where((d) => (d['category'] ?? 'Other').toString() == c).length,
    ];
    final maxCount = counts.fold<int>(0, (a, b) => a > b ? a : b);
    if (maxCount == 0) {
      return (values: [0.22, 0.34, 0.28, 0.20, 0.18, 0.15], highlight: 0);
    }
    final values = counts.map((c) => (c / maxCount).clamp(0.16, 1.0)).toList();
    final highlight = counts.indexOf(maxCount);
    return (values: values, highlight: highlight);
  }

  Widget _buildSearchBar() {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Container(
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
        child: Row(
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Icon(Icons.search, color: p.accent, size: 19),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                style: TextStyle(fontSize: 13.5, color: p.ink),
                decoration: InputDecoration(
                  hintText: 'Search title, card, tag, CVV or OCR text…',
                  hintStyle: TextStyle(fontSize: 12.5, color: p.faint),
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
            if (searchQuery.isNotEmpty)
              GestureDetector(
                onTap: _clearSearch,
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Icon(Icons.close, color: p.muted, size: 18),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryChips() {
    final p = context.palette;
    final chips = ['All', ...categories];
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: chips.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final chip = chips[i];
          final selected = selectedCategory == chip && !_onlyExpiring;
          return GestureDetector(
            onTap: () => setState(() {
              selectedCategory = chip;
              _onlyExpiring = false;
            }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 110),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: selected ? p.accent : p.surface,
                borderRadius: BorderRadius.circular(3),
                border: Border.all(
                  color: selected ? p.highlight : p.border,
                  width: 1.8,
                ),
              ),
              child: Text(
                chip.toUpperCase(),
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? p.onAccent : p.ink,
                  letterSpacing: 1,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final filtered = _filtered;
    final allDocs = _docs;
    final cardsCount = allDocs
        .where((d) => (d['category'] ?? '').toString() == 'Cards')
        .length;
    final bars = _categoryBars(allDocs);
    final expirySummary = ExpiryService.summarize(allDocs);
    final hasExpiryAlert =
        expirySummary.expired > 0 || expirySummary.expiringSoon > 0;
    final hasActiveFilter =
        selectedCategory != 'All' || searchQuery.trim().isNotEmpty || _onlyExpiring;

    return Scaffold(
      backgroundColor: p.canvas,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            pinned: true,
            backgroundColor: p.surface,
            foregroundColor: p.ink,
            elevation: 0,
            bottom: PreferredSize(
              preferredSize: const Size.fromHeight(2),
              child: Container(height: 2, color: p.border),
            ),
            title: Text(
              'DOCUMENTS',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: p.ink,
                letterSpacing: 2,
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Analyze & fix all documents',
                icon: Icon(Icons.auto_fix_high_outlined, color: p.accent),
                onPressed: _showAnalyzerSheet,
              ),
              IconButton(
                tooltip: 'Settings & Backup',
                icon: Icon(Icons.settings_outlined, color: p.ink),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const SettingsScreen()),
                ).then((_) => setState(() {})),
              ),
              if (_scanning)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: p.accent,
                    ),
                  ),
                ),
            ],
          ),

          DashboardHeader(
            totalDocs: allDocs.length,
            cardsCount: cardsCount,
            lastAdded: _lastAdded,
            barValues: bars.values,
            highlightBarIndex: bars.highlight,
            onRunAnalyzer: _showAnalyzerSheet,
            onToggleAutoDaily: _toggleAutoDaily,
          ),

          // Expiry alert banner
          if (hasExpiryAlert)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                child: GestureDetector(
                  onTap: () => setState(() => _onlyExpiring = !_onlyExpiring),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: _onlyExpiring
                          ? p.danger
                          : p.danger.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: p.danger, width: 1.8),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: _onlyExpiring ? RiptideColors.abyss : p.danger,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            [
                              if (expirySummary.expired > 0)
                                '${expirySummary.expired} expired',
                              if (expirySummary.expiringSoon > 0)
                                '${expirySummary.expiringSoon} expiring within 60d',
                            ].join(' • ').toUpperCase(),
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: _onlyExpiring
                                  ? RiptideColors.abyss
                                  : p.danger,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                        Text(
                          _onlyExpiring ? 'CLEAR' : 'VIEW',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: _onlyExpiring
                                ? RiptideColors.abyss
                                : p.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          if (allDocs.isNotEmpty)
            SliverToBoxAdapter(
              child: Column(
                children: [
                  _buildSearchBar(),
                  const SizedBox(height: 10),
                  _buildCategoryChips(),
                  const SizedBox(height: 10),
                ],
              ),
            ),

          if (filtered.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        hasActiveFilter
                            ? Icons.search_off_outlined
                            : Icons.folder_open_outlined,
                        size: 54,
                        color: p.accent,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        hasActiveFilter
                            ? 'NO MATCHES FOUND'
                            : 'NO DOCUMENTS YET',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                          letterSpacing: 1.2,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        hasActiveFilter
                            ? 'Try another category or clear your filters'
                            : 'Upload or scan a card or ID to get started',
                        style: TextStyle(fontSize: 13, color: p.muted),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        onPressed: hasActiveFilter
                            ? () {
                                _clearSearch();
                                setState(() {
                                  selectedCategory = 'All';
                                  _onlyExpiring = false;
                                });
                              }
                            : () => _showAddSheet(context),
                        child: Text(
                          hasActiveFilter ? 'RESET FILTERS' : 'ADD DOCUMENT',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.74,
                ),
                delegate: SliverChildBuilderDelegate((context, i) {
                  final doc = filtered[i];
                  final docId = (doc['id'] ?? '').toString();
                  return _DocCard(
                    doc: doc,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DocumentDetailScreen(
                          docId: docId,
                          onDelete: () => deleteDocumentById(docId),
                          onRescan: _rescanById,
                        ),
                      ),
                    ).then((_) => setState(() {})),
                    onDelete: () => deleteDocumentById(docId),
                  );
                }, childCount: filtered.length),
              ),
            ),
        ],
      ),
      floatingActionButton: _PixelFab(onPressed: () => _showAddSheet(context)),
    );
  }

  void _showAddSheet(BuildContext context) {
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
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 34),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'ADD TO VAULT',
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: p.ink,
                  letterSpacing: 1.8,
                ),
              ),
              const SizedBox(height: 14),
              _sheetOption(
                icon: Icons.credit_card_outlined,
                label: 'Add Card (Front + Back)',
                bg: p.accent,
                fg: p.onAccent,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  addCardFrontBack();
                },
              ),
              const SizedBox(height: 10),
              _sheetOption(
                icon: Icons.upload_file_outlined,
                label: 'Upload File (Encrypted)',
                bg: RiptideColors.ice,
                fg: RiptideColors.abyss,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  addDocument();
                },
              ),
              const SizedBox(height: 10),
              _sheetOption(
                icon: Icons.document_scanner_outlined,
                label: 'Scan with Camera',
                bg: p.surfaceAlt,
                fg: p.ink,
                onTap: () {
                  Navigator.pop(sheetCtx);
                  scanDocument();
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sheetOption({
    required IconData icon,
    required String label,
    required Color bg,
    required Color fg,
    required VoidCallback onTap,
  }) {
    final p = context.palette;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: bg,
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
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        child: Row(
          children: [
            Icon(icon, color: fg, size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PixelFab extends StatelessWidget {
  const _PixelFab({required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return GestureDetector(
      onTap: onPressed,
      child: Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: p.accent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: p.highlight, width: 2),
          boxShadow: [
            BoxShadow(
              color: p.shadow,
              offset: const Offset(4, 4),
              blurRadius: 0,
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.add, color: p.onAccent, size: 20),
            const SizedBox(width: 6),
            Text(
              'ADD',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: p.onAccent,
                letterSpacing: 1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DocCard extends StatelessWidget {
  const _DocCard({
    required this.doc,
    required this.onTap,
    required this.onDelete,
  });

  final Map<String, dynamic> doc;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final category = (doc['category'] ?? 'Other').toString();
    final catColor = RiptideColors.categoryColors[category] ?? p.hairline;
    final onCat = RiptideColors.onCategory(category);
    final title = (doc['title'] ?? 'Untitled').toString();
    final pinned = doc['pinned'] == true;
    final expiryInfo = ExpiryService.evaluate(doc);
    final status = doc['ocrStatus']?.toString();
    final scanning = status == 'pending';
    final scanned = status == 'done';
    final failed = status == 'failed';
    final dateStr = doc['date']?.toString() ?? '';
    final date = DateTime.tryParse(dateStr);
    final dateLabel = date != null
        ? '${date.day}/${date.month}/${date.year}'
        : '';

    final subtitle = _subtitleFromFields(doc['fields']);
    final tags = doc['tags'] is List
        ? (doc['tags'] as List).map((e) => e.toString()).take(2).toList()
        : const <String>[];

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: pinned ? p.accent : p.border,
            width: pinned ? 2.2 : 2,
          ),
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
            Container(
              height: 6,
              decoration: BoxDecoration(
                color: catColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(2),
                  topRight: Radius.circular(2),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: catColor,
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(color: p.border, width: 1.5),
                          ),
                          child: Icon(
                            _iconFor(category),
                            color: onCat,
                            size: 19,
                          ),
                        ),
                        const Spacer(),
                        if (pinned)
                          Padding(
                            padding: const EdgeInsets.only(right: 4),
                            child: Icon(
                              Icons.push_pin,
                              size: 14,
                              color: p.accent,
                            ),
                          ),
                        if (doc['_sem'] == true)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: RiptideColors.ocean,
                              borderRadius: BorderRadius.circular(2),
                              border: Border.all(
                                color: RiptideColors.ice,
                                width: 1,
                              ),
                            ),
                            child: const Text(
                              'AI',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                color: RiptideColors.ice,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: p.ink,
                        height: 1.25,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: p.accent,
                        ),
                      ),
                    ],
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: catColor.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(2),
                            border: Border.all(color: catColor, width: 1),
                          ),
                          child: Text(
                            category.toUpperCase(),
                            style: TextStyle(
                              fontSize: 8.2,
                              fontWeight: FontWeight.w800,
                              color: p.ink,
                            ),
                          ),
                        ),
                        if (expiryInfo.state == ExpiryState.expired ||
                            expiryInfo.state == ExpiryState.expiringSoon)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: p.danger.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(2),
                              border: Border.all(color: p.danger, width: 1),
                            ),
                            child: Text(
                              expiryInfo.badgeLabel,
                              style: TextStyle(
                                fontSize: 8,
                                fontWeight: FontWeight.w800,
                                color: p.danger,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (tags.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        tags.map((t) => '#$t').join(' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w600,
                          color: p.muted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 5),
                    if (scanning)
                      Row(
                        children: [
                          SizedBox(
                            width: 10,
                            height: 10,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.5,
                              color: p.accent,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Analyzing…',
                            style: TextStyle(fontSize: 10, color: p.muted),
                          ),
                        ],
                      )
                    else if (scanned)
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: p.success,
                              borderRadius: BorderRadius.circular(1),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Analyzed',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: p.success,
                            ),
                          ),
                        ],
                      )
                    else if (failed)
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: p.danger,
                              borderRadius: BorderRadius.circular(1),
                            ),
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              'Scan failed',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: p.danger,
                              ),
                            ),
                          ),
                        ],
                      ),
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            dateLabel,
                            style: TextStyle(fontSize: 10, color: p.faint),
                          ),
                        ),
                        GestureDetector(
                          onTap: onDelete,
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: p.danger.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(3),
                              border: Border.all(
                                color: p.danger.withValues(alpha: 0.45),
                                width: 1,
                              ),
                            ),
                            child: Icon(
                              Icons.delete_outline,
                              color: p.danger,
                              size: 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String? _subtitleFromFields(dynamic fields) {
    if (fields is! Map) return null;
    final card = fields['cardNumber']?.toString();
    if (card != null && card.length >= 4) {
      final tail = card.replaceAll(' ', '');
      final last4 = tail.length >= 4 ? tail.substring(tail.length - 4) : tail;
      final brand = fields['cardBrand']?.toString();
      return brand != null ? '$brand •••• $last4' : '•••• $last4';
    }
    final pan = fields['pan']?.toString();
    if (pan != null) return pan;
    final aadhaar = fields['aadhaar']?.toString();
    if (aadhaar != null && aadhaar.length >= 4) {
      final digits = aadhaar.replaceAll(' ', '');
      return 'XXXX ${digits.substring(digits.length - 4)}';
    }
    return fields['name']?.toString();
  }
}
