import 'dart:convert';
import 'dart:math';

import 'package:ai_core_codespark/ai_core_codespark.dart';
import 'package:flutter/foundation.dart';

import 'vault_store.dart';

/// Status of the on-device semantic engine.
enum EmbeddingStatus {
  /// User has not been asked yet.
  undecided,

  /// Model downloading / loading.
  initializing,

  /// Ready for embedding + search.
  ready,

  /// User declined or initialization failed — app stays keyword-only.
  unavailable,
}

/// On-device semantic layer powered by a quantized MiniLM model (downloaded
/// once, runs fully offline, no API keys). Provides:
///  - semantic vault search (hybrid with the keyword search)
///  - smart auto-categorization of OCR text
///  - "related documents" suggestions
class EmbeddingService {
  EmbeddingService._();

  static final EmbeddingService instance = EmbeddingService._();

  static const _settingKey = 'semSearch';
  static const _searchThreshold = 0.30;
  static const _categoryThreshold = 0.30;
  static const _relatedThreshold = 0.40;

  EmbeddingStatus status = EmbeddingStatus.undecided;
  CodesparkEngine? _engine;
  Future<bool>? _initFuture;

  /// Seed exemplars per category — the doc embedding is compared against
  /// these to auto-classify without any keyword hardcoding.
  static const _categorySeeds = <String, List<String>>{
    'Cards': [
      'credit card debit card sbi card hdfc icici bank payment card cvv valid thru',
      'visa mastercard rupay amex cardholder signature strip',
    ],
    'ID': [
      'aadhaar card unique identification identity proof resident',
      'pan card permanent account number income tax identity',
      'passport travel identity document',
      'voter id election commission identity card',
    ],
    'Tax': [
      'income tax return itr form 16 tax filing acknowledgement',
      'tax receipt gst tax payment challan',
    ],
    'Education': [
      'degree certificate marksheet transcript examination results',
      'school college university education certificate transfer certificate',
    ],
    'Vehicle': [
      'driving licence rto transport vehicle document',
      'vehicle registration certificate rc book car bike',
      'vehicle insurance policy motor insurance',
    ],
    'Other': [
      'rent agreement property electricity bill water bill utility',
      'birth certificate marriage certificate insurance policy document',
    ],
  };

  bool get isReady => status == EmbeddingStatus.ready;

  /// Whether the user already made a choice in a previous session.
  void loadSavedChoice() {
    final saved = VaultStore.settings.get(_settingKey)?.toString();
    if (saved == 'declined') {
      status = EmbeddingStatus.unavailable;
    } else if (saved == 'enabled') {
      status = EmbeddingStatus.initializing;
    }
  }

  /// Initializes the engine (downloads the model on first use). Returns true
  /// when ready. Concurrent calls share one initialization.
  Future<bool> ensureInitialized({
    void Function(int received, int total)? onProgress,
  }) async {
    if (isReady) return true;
    if (status == EmbeddingStatus.unavailable) return false;
    _initFuture ??= _doInit(onProgress);
    return _initFuture!;
  }

  Future<bool> _doInit(void Function(int, int)? onProgress) async {
    status = EmbeddingStatus.initializing;
    try {
      final engine = CodesparkEngine(model: ModelCatalog.miniLmL6V2);
      await engine.initialize(
        onProgress: onProgress != null
            ? (received, total) => onProgress(received, total)
            : null,
      );
      _engine = engine;
      status = EmbeddingStatus.ready;
      await VaultStore.settings.put(_settingKey, 'enabled');
      return true;
    } catch (e) {
      debugPrint('Embedding init failed: $e');
      status = EmbeddingStatus.unavailable;
      _initFuture = null;
      return false;
    }
  }

  void decline() {
    status = EmbeddingStatus.unavailable;
    VaultStore.settings.put(_settingKey, 'declined');
  }

  /// Quietly warms up at unlock time if the user already opted in, and
  /// backfills embeddings for documents that don't have one yet.
  Future<void> warmup() async {
    if (status != EmbeddingStatus.initializing) return;
    final ok = await ensureInitialized();
    if (!ok) return;
    await backfill();
  }

  /// Embeds all documents that are missing an embedding.
  Future<void> backfill() async {
    if (!isReady) return;
    final box = VaultStore.documents;
    for (var i = 0; i < box.length; i++) {
      final doc = box.getAt(i);
      if (doc is! Map || doc['emb'] != null) continue;
      await embedAndStoreAt(i, Map<String, dynamic>.from(doc));
    }
  }

  // ── Embedding ───────────────────────────────────────────────────────────────

  /// The text representation of a document used for embedding.
  static String docText(Map<String, dynamic> doc) {
    final parts = <String>[
      (doc['title'] ?? '').toString(),
      (doc['category'] ?? '').toString(),
    ];
    final fields = doc['fields'];
    if (fields is Map) {
      for (final v in fields.values) {
        final s = v.toString().trim();
        if (s.isNotEmpty && s.length < 200) parts.add(s);
      }
    }
    final ocr = (doc['ocrText'] ?? '').toString();
    if (ocr.isNotEmpty) {
      parts.add(ocr.length > 500 ? ocr.substring(0, 500) : ocr);
    }
    return parts.join(' ').trim();
  }

  static Float32List? decodeEmbedding(dynamic stored) {
    if (stored is! String || stored.isEmpty) return null;
    try {
      final bytes = base64Decode(stored);
      return bytes.buffer.asFloat32List(0, bytes.lengthInBytes ~/ 4);
    } catch (_) {
      return null;
    }
  }

  static String encodeEmbedding(Float32List vector) {
    final bytes = vector.buffer.asUint8List(0, vector.lengthInBytes);
    return base64Encode(bytes);
  }

  /// Computes and persists the embedding for the document at [index].
  Future<void> embedAndStoreAt(int index, Map<String, dynamic> doc) async {
    final text = docText(doc);
    if (text.length < 8) return;
    final vec = await embed(text);
    if (vec == null) return;
    doc['emb'] = encodeEmbedding(vec);
    await VaultStore.documents.putAt(index, doc);
  }

  Future<Float32List?> embed(String text) async {
    if (!isReady || _engine == null) return null;
    try {
      return await _engine!.embed(text);
    } catch (e) {
      debugPrint('embed failed: $e');
      return null;
    }
  }

  static double cosine(Float32List a, Float32List b) {
    if (a.length != b.length || a.isEmpty) return 0;
    // MiniLM output is L2-normalized, but normalize defensively.
    var dot = 0.0, na = 0.0, nb = 0.0;
    for (var i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    final denom = sqrt(na) * sqrt(nb);
    return denom == 0 ? 0 : dot / denom;
  }

  // ── Semantic search ─────────────────────────────────────────────────────────

  /// Documents whose stored embedding is semantically close to [query].
  /// Returns (doc, boxIndex, score) sorted by score.
  Future<List<({Map<String, dynamic> doc, int index, double score})>>
  searchDocs(String query) async {
    if (!isReady || query.trim().length < 2) return const [];
    final qv = await embed(query);
    if (qv == null) return const [];
    final results = <({Map<String, dynamic> doc, int index, double score})>[];
    final box = VaultStore.documents;
    for (var i = 0; i < box.length; i++) {
      final raw = box.getAt(i);
      if (raw is! Map) continue;
      final emb = decodeEmbedding(raw['emb']);
      if (emb == null) continue;
      final score = cosine(qv, emb);
      if (score >= _searchThreshold) {
        results.add((
          doc: Map<String, dynamic>.from(raw),
          index: i,
          score: score,
        ));
      }
    }
    results.sort((a, b) => b.score.compareTo(a.score));
    return results;
  }

  /// Best matching category for the document's text, or null when the score
  /// is too low to be confident. Seed embeddings are computed once and cached.
  Future<String?> suggestCategory(Map<String, dynamic> doc) async {
    if (!isReady) return null;
    final text = docText(doc);
    if (text.length < 12) return null;
    final dv = await embed(text);
    if (dv == null) return null;

    String? best;
    var bestScore = -1.0;
    for (final entry in _categorySeeds.entries) {
      // Score against each seed phrase; category takes the max.
      for (final seed in entry.value) {
        final sv = await _seedVector(seed);
        if (sv == null) continue;
        final score = cosine(dv, sv);
        if (score > bestScore) {
          bestScore = score;
          best = entry.key;
        }
      }
    }
    if (bestScore >= _categoryThreshold) return best;
    return null;
  }

  final Map<String, Float32List> _seedCache = {};
  final Set<String> _failedSeeds = {};

  Future<Float32List?> _seedVector(String seed) async {
    final cached = _seedCache[seed];
    if (cached != null) return cached;
    if (_failedSeeds.contains(seed)) return null;
    final v = await embed(seed);
    if (v == null || v.isEmpty) {
      _failedSeeds.add(seed);
      return null;
    }
    _seedCache[seed] = v;
    return v;
  }

  /// Documents similar to [doc] (used for "Related documents" + dupe hints).
  Future<List<({Map<String, dynamic> doc, double score})>> relatedDocs(
    Map<String, dynamic> doc, {
    int limit = 3,
    String? excludeId,
  }) async {
    if (!isReady) return const [];
    final self = decodeEmbedding(doc['emb']) ?? await embed(docText(doc));
    if (self == null) return const [];
    final box = VaultStore.documents;
    final results = <({Map<String, dynamic> doc, double score})>[];
    for (var i = 0; i < box.length; i++) {
      final raw = box.getAt(i);
      if (raw is! Map) continue;
      if (excludeId != null && raw['id'] == excludeId) continue;
      final emb = decodeEmbedding(raw['emb']);
      if (emb == null) continue;
      final score = cosine(self, emb);
      if (score >= _relatedThreshold) {
        results.add((doc: Map<String, dynamic>.from(raw), score: score));
      }
    }
    results.sort((a, b) => b.score.compareTo(a.score));
    return results.take(limit).toList();
  }
}
