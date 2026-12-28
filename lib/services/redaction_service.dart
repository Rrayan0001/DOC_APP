import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import 'ocr_service.dart';

/// Categories of sensitive information that can be redacted.
enum RedactField { numbers, name, dob, address }

/// On-device redaction: detects sensitive regions on a document using ML Kit
/// element bounding boxes and destroys them with irreversible pixelation.
class RedactionService {
  RedactionService._();

  // ── Classification (pure, unit-tested) ──────────────────────────────────────

  static final _aadhaarRe = RegExp(r'\b\d{4}[\s-]?\d{4}[\s-]?\d{4}\b');
  static final _aadhaarMaskedRe = RegExp(r'X{4}[\s-]?X{4}[\s-]?\d{4}');
  static final _panRe = RegExp(r'\b[A-Z]{5}\d{4}[A-Z]\b');
  static final _digitRunRe = RegExp(r'(?<!\d)(?:\d[ -]?){12,18}\d(?!\d)');
  static final _cvvRe = RegExp(
    r'\b(?:CVV|CVC|CID|CVV2|CVC2)\s*[:#\-]?\s*\d{3,4}\b',
    caseSensitive: false,
  );
  static final _passportRe = RegExp(r'\b[A-Z]\d{7}\b');
  static final _dobLabelRe = RegExp(
    r'\b(D\.?O\.?B|DATE OF BIRTH|BIRTH DATE)\b',
    caseSensitive: false,
  );
  static final _pincodeRe = RegExp(r'\b\d{6}\b');
  static final _dateRe = RegExp(r'\b\d{1,2}[\/\-\.]\d{1,2}[\/\-\.]\d{2,4}\b');

  /// True when [lineText] should be redacted for the given [field].
  static bool lineShouldRedact(
    String lineText,
    Set<RedactField> fields,
    Map<String, dynamic> knownFields,
  ) {
    final line = _norm(lineText);
    if (line.isEmpty) return false;

    if (fields.contains(RedactField.numbers)) {
      if (_aadhaarRe.hasMatch(lineText) ||
          _aadhaarMaskedRe.hasMatch(lineText.toUpperCase()) ||
          _panRe.hasMatch(lineText) ||
          _digitRunRe.hasMatch(lineText) ||
          _cvvRe.hasMatch(lineText) ||
          _passportRe.hasMatch(lineText)) {
        return true;
      }
    }

    if (fields.contains(RedactField.dob)) {
      if (_dobLabelRe.hasMatch(lineText)) return true;
      final dob = _norm(knownFields['dob']?.toString() ?? '');
      if (dob.isNotEmpty && line.contains(dob)) return true;
      // A plain date line matches if the doc knows a DOB with the same
      // date parts (tolerates dd/mm vs d/m formatting differences).
      final dobDigits = dob.replaceAll(RegExp(r'[^0-9]'), '');
      if (dobDigits.length >= 6 && _dateRe.hasMatch(lineText)) {
        final dateStr = _dateRe.firstMatch(lineText)!.group(0)!;
        if (_datesEquivalent(dateStr, knownFields['dob'].toString())) {
          return true;
        }
      }
    }

    final name = _norm(knownFields['name']?.toString() ?? '');
    if (fields.contains(RedactField.name) &&
        name.length >= 3 &&
        line.contains(name)) {
      return true;
    }

    if (fields.contains(RedactField.address)) {
      final address = _norm(knownFields['address']?.toString() ?? '');
      if (address.isNotEmpty && _tokenOverlap(line, address)) return true;
      // Pincode lines are strong address signals on ID documents.
      if (_pincodeRe.hasMatch(lineText) &&
          RegExp(r'[A-Za-z]').allMatches(lineText).length >= 6) {
        return true;
      }
    }

    return false;
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  /// dd/mm/yyyy vs d/m/yyyy equivalence: same integer date parts.
  static bool _datesEquivalent(String a, String b) {
    final pa = _dateParts(a);
    final pb = _dateParts(b);
    if (pa == null || pb == null || pa.length != pb.length) return false;
    for (var i = 0; i < pa.length; i++) {
      if (pa[i] != pb[i]) return false;
    }
    return true;
  }

  static List<int>? _dateParts(String s) {
    final parts = s
        .split(RegExp(r'[^0-9]+'))
        .where((e) => e.isNotEmpty)
        .map(int.parse)
        .toList();
    return (parts.length == 2 || parts.length == 3) ? parts : null;
  }

  /// ≥ half of the address tokens (length ≥ 4) appear in the line.
  /// Punctuation is stripped before comparing.
  static bool _tokenOverlap(String line, String address) {
    final tokens = address
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((t) => t.length >= 4 && RegExp(r'[a-z]').hasMatch(t))
        .toSet();
    if (tokens.isEmpty) return false;
    var hits = 0;
    for (final t in tokens) {
      if (line.contains(t)) hits++;
    }
    return hits >= (tokens.length / 2).ceil();
  }

  // ── Detection ───────────────────────────────────────────────────────────────

  /// Selects the rectangles to destroy from a full OCR result. Numbers hit
  /// only the digit-bearing elements; other fields hit the whole line.
  static List<Rect> detectRegions(
    RecognizedText ocr,
    Set<RedactField> fields,
    Map<String, dynamic> knownFields,
  ) {
    final rects = <Rect>[];
    for (final block in ocr.blocks) {
      for (final line in block.lines) {
        if (!lineShouldRedact(line.text, fields, knownFields)) continue;
        final numbersOnly = !lineShouldRedact(line.text, {
          RedactField.dob,
          RedactField.name,
          RedactField.address,
        }, knownFields);
        var hit = false;
        for (final element in line.elements) {
          if (numbersOnly && !RegExp(r'[\dXx]').hasMatch(element.text))
            continue;
          if (element.boundingBox.width > 1) {
            rects.add(element.boundingBox);
            hit = true;
          }
        }
        if (!hit && line.boundingBox.width > 1) {
          rects.add(line.boundingBox);
        }
      }
    }
    return _mergeRects(rects);
  }

  /// Union overlapping rectangles so blocks are pixelated in one pass.
  static List<Rect> _mergeRects(List<Rect> input) {
    final rects = List<Rect>.from(input);
    var merged = true;
    while (merged) {
      merged = false;
      for (var i = 0; i < rects.length; i++) {
        for (var j = i + 1; j < rects.length; j++) {
          if (rects[i].overlaps(rects[j].inflate(4))) {
            rects[i] = rects[i].expandToInclude(rects[j]);
            rects.removeAt(j);
            merged = true;
            break;
          }
        }
        if (merged) break;
      }
    }
    return rects;
  }

  // ── Redaction ───────────────────────────────────────────────────────────────

  /// Produces redacted copies of [paths]. Returns the list of created files —
  /// empty when nothing sensitive was found or the file type is unsupported.
  static Future<List<String>> redactFiles({
    required List<String> paths,
    required Set<RedactField> fields,
    Map<String, dynamic>? knownFields,
  }) async {
    final out = <String>[];
    for (final path in paths) {
      try {
        final result = await _redactFile(path, fields, knownFields ?? {});
        if (result != null) out.add(result);
      } catch (_) {
        // Skip files that fail; never share a half-redacted copy.
      }
    }
    return out;
  }

  static Future<String?> _redactFile(
    String path,
    Set<RedactField> fields,
    Map<String, dynamic> knownFields,
  ) async {
    if (!OcrService.isSupported) return null;
    final file = File(path);
    if (!file.existsSync()) return null;

    final ocr = await OcrService.recognizeDetailed(path);
    if (ocr == null) return null;
    final rects = detectRegions(ocr, fields, knownFields);
    if (rects.isEmpty) return null;

    final isPdf = path.toLowerCase().endsWith('.pdf');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    return isPdf
        ? _redactPdf(path, rects, stamp)
        : _redactImage(path, rects, stamp);
  }

  static Future<String?> _redactImage(
    String path,
    List<Rect> rects,
    int stamp,
  ) async {
    final bytes = await File(path).readAsBytes();
    final out = await Isolate.run(() => _pixelateToBytes(bytes, rects));
    if (out == null) return null;
    final dir = await _tempDir();
    final file = File('${dir.path}/redacted_$stamp.png');
    await file.writeAsBytes(out);
    return file.path;
  }

  static Future<String?> _redactPdf(
    String path,
    List<Rect> rects,
    int stamp,
  ) async {
    final doc = await PdfDocument.openFile(path);
    final dir = await _tempDir();
    String? created;
    try {
      for (var i = 0; i < doc.pages.length && i < 5; i++) {
        final page = doc.pages[i];
        try {
          await page.ensureLoaded();
          final aspect = page.height / page.width;
          final rendered = await page.render(
            fullWidth: 1400.0,
            fullHeight: (1400 * aspect).round().toDouble(),
          );
          if (rendered == null) continue;
          try {
            final image = img.Image.fromBytes(
              width: rendered.width,
              height: rendered.height,
              bytes: rendered.pixels.buffer,
              numChannels: 4,
              order: img.ChannelOrder.bgra,
            );
            _pixelateRegions(image, rects);
            final file = File('${dir.path}/redacted_${stamp}_p$i.png');
            await file.writeAsBytes(img.encodePng(image));
            created ??= file.path;
          } finally {
            rendered.dispose();
          }
        } catch (_) {
          // Skip failed pages.
        }
      }
    } finally {
      await doc.dispose();
    }
    return created;
  }

  static Future<Directory> _tempDir() async {
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}/govvault_redacted');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

  // ── Pixelation (runs inside an isolate for images) ──────────────────────────

  static Uint8List? _pixelateToBytes(Uint8List bytes, List<Rect> rects) {
    try {
      final image = img.decodeImage(bytes);
      if (image == null) return null;
      _pixelateRegions(image, rects);
      return img.encodePng(image);
    } catch (_) {
      return null;
    }
  }

  /// Irreversible block-averaging pixelation over [rects] (with padding).
  static void _pixelateRegions(img.Image image, List<Rect> rects) {
    const block = 18;
    const pad = 6.0;
    for (final r in rects) {
      final x0 = (r.left - pad).floor().clamp(0, image.width - 1);
      final y0 = (r.top - pad).floor().clamp(0, image.height - 1);
      final x1 = (r.right + pad).ceil().clamp(1, image.width);
      final y1 = (r.bottom + pad).ceil().clamp(1, image.height);
      for (var by = y0; by < y1; by += block) {
        for (var bx = x0; bx < x1; bx += block) {
          final bw = min(block, x1 - bx);
          final bh = min(block, y1 - by);
          var rs = 0, gs = 0, bs = 0, n = 0;
          for (var y = by; y < by + bh; y++) {
            for (var x = bx; x < bx + bw; x++) {
              final p = image.getPixel(x, y);
              rs += p.r.toInt();
              gs += p.g.toInt();
              bs += p.b.toInt();
              n++;
            }
          }
          if (n == 0) continue;
          img.fillRect(
            image,
            x1: bx,
            y1: by,
            x2: bx + bw - 1,
            y2: by + bh - 1,
            color: img.ColorRgb8(rs ~/ n, gs ~/ n, bs ~/ n),
            alphaBlend: false,
          );
        }
      }
    }
  }
}
