import 'dart:io';

import 'package:flutter/foundation.dart';

import 'document_parser.dart';
import 'embedding_service.dart';
import 'ocr_service.dart';
import 'vault_store.dart';

/// Summary of an internal vault analysis pass.
class AnalysisReport {
  const AnalysisReport({
    required this.checked,
    required this.updated,
    required this.cardsFixed,
    required this.ocrRescanned,
    required this.errors,
    required this.finishedAt,
  });

  final int checked;
  final int updated;
  final int cardsFixed;
  final int ocrRescanned;
  final int errors;
  final DateTime finishedAt;

  String get summary {
    if (checked == 0) return 'No documents to analyze';
    final parts = <String>['Checked $checked doc${checked == 1 ? '' : 's'}'];
    if (cardsFixed > 0) {
      parts.add('fixed $cardsFixed card${cardsFixed == 1 ? '' : 's'}');
    } else if (updated > 0) {
      parts.add('updated $updated');
    } else {
      parts.add('all up to date');
    }
    if (errors > 0) parts.add('$errors error${errors == 1 ? '' : 's'}');
    return parts.join(' • ');
  }
}

/// Live progress exposed to the UI during an analysis run.
class AnalysisProgress {
  const AnalysisProgress({
    required this.running,
    required this.current,
    required this.total,
    this.currentTitle = '',
    this.lastReport,
  });

  final bool running;
  final int current;
  final int total;
  final String currentTitle;
  final AnalysisReport? lastReport;

  double get fraction => total <= 0 ? 0 : (current / total).clamp(0.0, 1.0);
}

/// Internal on-device analyzer that audits and repairs all stored documents
/// (especially credit/debit cards that may have been misclassified as Aadhaar,
/// missing CVV/expiry, or polluted with bank names in the holder name field).
///
/// Runs automatically once every 24 hours when the user opens/resumes the
/// vault (if enabled), and can be triggered manually at any time.
/// Uses the upgraded [DocumentParser] plus the on-device MiniLM embedding
/// engine (when enabled) — 100% offline, nothing leaves the device.
class VaultAnalyzerService {
  VaultAnalyzerService._();

  static final VaultAnalyzerService instance = VaultAnalyzerService._();

  static const _lastRunKey = 'lastDailyAnalysis';
  static const _autoDailyKey = 'autoAnalyzeDaily';
  static const _lastSummaryKey = 'lastAnalysisSummary';
  static const dailyInterval = Duration(hours: 24);

  final ValueNotifier<AnalysisProgress> progress = ValueNotifier(
    const AnalysisProgress(running: false, current: 0, total: 0),
  );

  bool _running = false;
  bool get isRunning => _running;

  bool get autoDailyEnabled {
    final v = VaultStore.settings.get(_autoDailyKey);
    return v is bool ? v : true;
  }

  set autoDailyEnabled(bool value) {
    VaultStore.settings.put(_autoDailyKey, value);
  }

  DateTime? get lastRunAt {
    final raw = VaultStore.settings.get(_lastRunKey)?.toString();
    return raw == null ? null : DateTime.tryParse(raw);
  }

  String? get lastSummary => VaultStore.settings.get(_lastSummaryKey)?.toString();

  bool get isDueForDailyRun {
    if (!autoDailyEnabled) return false;
    final last = lastRunAt;
    if (last == null) return VaultStore.documents.isNotEmpty;
    return DateTime.now().difference(last) >= dailyInterval;
  }

  /// Runs the daily analysis pass only if 24 hours have passed since the last
  /// check and auto-analysis is enabled.
  Future<AnalysisReport?> maybeRunDaily() async {
    if (_running || !isDueForDailyRun) return null;
    return analyzeAll(rescanMissingOcr: true);
  }

  /// Analyzes every document in the vault and repairs fields/categories.
  ///
  /// - When [rescanAllImages] is true, re-runs on-device ML Kit OCR on every
  ///   existing image/PDF (useful for manual "Fix All" when OCR missed CVV or
  ///   card digits).
  /// - When [rescanMissingOcr] is true, only re-runs OCR on docs with missing,
  ///   failed, or suspect card data.
  Future<AnalysisReport> analyzeAll({
    bool rescanMissingOcr = true,
    bool rescanAllImages = false,
  }) async {
    if (_running) {
      return progress.value.lastReport ??
          AnalysisReport(
            checked: 0,
            updated: 0,
            cardsFixed: 0,
            ocrRescanned: 0,
            errors: 0,
            finishedAt: DateTime.now(),
          );
    }

    _running = true;
    final box = VaultStore.documents;
    // Snapshot stable document IDs so concurrent deletes cannot shift indices.
    final ids = <String>[];
    for (var i = 0; i < box.length; i++) {
      final raw = box.getAt(i);
      if (raw is Map && raw['id'] != null) {
        ids.add(raw['id'].toString());
      }
    }

    var checked = 0;
    var updated = 0;
    var cardsFixed = 0;
    var ocrRescanned = 0;
    var errors = 0;

    progress.value = AnalysisProgress(
      running: true,
      current: 0,
      total: ids.length,
      lastReport: progress.value.lastReport,
    );

    try {
      for (var i = 0; i < ids.length; i++) {
        final id = ids[i];
        final idx = VaultStore.indexOfDoc(id);
        if (idx < 0) continue;

        final doc = Map<String, dynamic>.from(box.getAt(idx) as Map);
        final title = (doc['title'] ?? 'Document').toString();
        progress.value = AnalysisProgress(
          running: true,
          current: i,
          total: ids.length,
          currentTitle: title,
          lastReport: progress.value.lastReport,
        );

        try {
          checked++;
          final result = await _analyzeOne(
            id: id,
            doc: doc,
            rescanMissingOcr: rescanMissingOcr,
            rescanAllImages: rescanAllImages,
          );
          if (result.changed) updated++;
          if (result.cardFixed) cardsFixed++;
          if (result.ocrRan) ocrRescanned++;
        } catch (e) {
          debugPrint('VaultAnalyzer error for $id: $e');
          errors++;
        }
      }

      final now = DateTime.now();
      final report = AnalysisReport(
        checked: checked,
        updated: updated,
        cardsFixed: cardsFixed,
        ocrRescanned: ocrRescanned,
        errors: errors,
        finishedAt: now,
      );
      await VaultStore.settings.put(_lastRunKey, now.toIso8601String());
      await VaultStore.settings.put(_lastSummaryKey, report.summary);
      progress.value = AnalysisProgress(
        running: false,
        current: ids.length,
        total: ids.length,
        lastReport: report,
      );
      return report;
    } finally {
      _running = false;
      if (progress.value.running) {
        progress.value = AnalysisProgress(
          running: false,
          current: ids.length,
          total: ids.length,
          lastReport: progress.value.lastReport,
        );
      }
    }
  }

  Future<({bool changed, bool cardFixed, bool ocrRan})> _analyzeOne({
    required String id,
    required Map<String, dynamic> doc,
    required bool rescanMissingOcr,
    required bool rescanAllImages,
  }) async {
    final oldFields = doc['fields'] is Map
        ? Map<String, dynamic>.from(doc['fields'] as Map)
        : <String, dynamic>{};
    final oldCategory = (doc['category'] ?? 'Other').toString();
    final title = (doc['title'] ?? '').toString();
    var ocrText = doc['ocrText']?.toString();
    var ocrRan = false;

    final suspectCard = _isSuspectCardDoc(title, oldCategory, oldFields, ocrText);
    final shouldOcr =
        OcrService.isSupported &&
        (rescanAllImages ||
            (rescanMissingOcr &&
                (ocrText == null ||
                    ocrText.trim().isEmpty ||
                    doc['ocrStatus'] == 'failed' ||
                    doc['ocrStatus'] == 'pending' ||
                    suspectCard)));

    if (shouldOcr) {
      final paths = _existingPaths(doc);
      if (paths.isNotEmpty) {
        final buffer = <String>[];
        for (final p in paths) {
          final t = await OcrService.extractText(p);
          if (t != null && t.trim().isNotEmpty) buffer.add(t.trim());
        }
        final extracted = buffer.isEmpty ? null : buffer.join('\n');
        if (extracted != null && extracted.isNotEmpty) {
          ocrText = extracted;
          ocrRan = true;
        }
      }
    }

    if (ocrText == null || ocrText.trim().isEmpty) {
      return (changed: false, cardFixed: false, ocrRan: ocrRan);
    }

    final newFields = DocumentParser.parse(ocrText, titleHint: title);

    // Determine improved category.
    var newCategory = oldCategory;
    final mapped = DocumentParser.categoryForType(
      newFields['documentType']?.toString(),
    );
    if (mapped != null) {
      newCategory = mapped;
    } else if (EmbeddingService.instance.isReady &&
        !newFields.containsKey('documentType')) {
      final temp = Map<String, dynamic>.from(doc)
        ..['ocrText'] = ocrText
        ..['fields'] = newFields;
      final suggested = await EmbeddingService.instance.suggestCategory(temp);
      if (suggested != null) newCategory = suggested;
    }

    final fieldsChanged = !mapEquals(oldFields, newFields);
    final catChanged = newCategory != oldCategory;
    final ocrChanged = ocrText != doc['ocrText'];
    final changed = fieldsChanged || catChanged || ocrChanged;

    final wasMisreadCard =
        suspectCard &&
        (DocumentParser.isCardType(newFields['documentType']?.toString()) ||
            newFields.containsKey('cardNumber')) &&
        ((oldFields.containsKey('aadhaar') && !newFields.containsKey('aadhaar')) ||
            oldFields['cardNumber'] != newFields['cardNumber'] ||
            oldFields['cvv'] != newFields['cvv'] ||
            oldFields['name'] != newFields['name'] ||
            oldFields['documentType'] != newFields['documentType']);

    // Re-resolve index by ID right before writing.
    final freshIndex = VaultStore.indexOfDoc(id);
    if (freshIndex < 0) {
      return (changed: false, cardFixed: false, ocrRan: ocrRan);
    }

    final updatedDoc = Map<String, dynamic>.from(
      VaultStore.documents.getAt(freshIndex) as Map,
    );
    updatedDoc['ocrText'] = ocrText;
    updatedDoc['fields'] = newFields;
    updatedDoc['ocrStatus'] = 'done';
    updatedDoc['category'] = newCategory;
    updatedDoc['lastAnalyzed'] = DateTime.now().toIso8601String();

    await VaultStore.documents.putAt(freshIndex, updatedDoc);

    // Refresh embedding if ready and text/fields changed or embedding missing.
    if (EmbeddingService.instance.isReady &&
        (changed || updatedDoc['emb'] == null)) {
      await EmbeddingService.instance.embedAndStoreAt(freshIndex, updatedDoc);
    }

    return (changed: changed, cardFixed: wasMisreadCard, ocrRan: ocrRan);
  }

  static bool _isSuspectCardDoc(
    String title,
    String category,
    Map<String, dynamic> fields,
    String? ocrText,
  ) {
    final hint = '$title ${ocrText ?? ''}'.toUpperCase();
    final mentionsCard =
        category == 'Cards' ||
        hint.contains('CARD') ||
        hint.contains('CREDIT') ||
        hint.contains('DEBIT') ||
        hint.contains('VISA') ||
        hint.contains('MASTERCARD') ||
        hint.contains('RUPAY') ||
        hint.contains('SBI') ||
        hint.contains('HDFC') ||
        hint.contains('ICICI') ||
        hint.contains('AMEX');
    if (!mentionsCard) return false;
    return fields.containsKey('aadhaar') ||
        !fields.containsKey('cardNumber') ||
        !fields.containsKey('cvv') ||
        !fields.containsKey('expiry');
  }

  static List<String> _existingPaths(Map<String, dynamic> doc) {
    final stored = doc['paths'];
    return <String>{
      if (doc['path'] != null) doc['path'].toString(),
      if (stored is List) ...stored.map((e) => e.toString()),
    }.where((p) => p.isNotEmpty && File(p).existsSync()).toList();
  }
}
