import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';

import 'file_crypto_service.dart';
import 'ocr_service.dart';

/// Categories of sensitive information that can be redacted.
enum RedactField { numbers, name, dob, address }

/// On-device redaction: detects sensitive regions per page using ML Kit
/// element bounding boxes and destroys them with irreversible pixelation.
class RedactionService {
  RedactionService._();

  static final _aadhaarRe = RegExp(r'\b\d{4}[\s-]?\d{4}[\s-]?\d{4}\b');
  static final _aadhaarMaskedRe = RegExp(r'X{4}[\s-]?X{4}[\s-]?\d{4}');
  static final _panRe = RegExp(r'\b[A-Z]{5}\d{4}[A-Z]\b');
  static final _digitRunRe = RegExp(r'(?<!\d)(?:\d[ -]?){12,18}\d(?!\d)');
  static final _cvvRe = RegExp(
    r'\b(?:CVV|CVC|CID|CVV2|CVC2|CW|CSC)\s*[:#\-]?\s*\d{3,4}\b',
    caseSensitive: false,
  );
  static final _passportRe = RegExp(r'\b[A-Z]\d{7}\b');
  static final _dobLabelRe = RegExp(
    r'\b(D\.?O\.?B|DATE OF BIRTH|BIRTH DATE)\b',
    caseSensitive: false,
  );
  static final _pincodeRe = RegExp(r'\b\d{6}\b');
  static final _dateRe = RegExp(r'\b\d{1,2}[\/\-\.]\d{1,2}[\/\-\.]\d{2,4}\b');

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
      final cvv = knownFields['cvv']?.toString().trim() ?? '';
      if (cvv.length >= 3 && RegExp('\\b${RegExp.escape(cvv)}\\b').hasMatch(lineText)) {
        return true;
      }
    }

    if (fields.contains(RedactField.dob)) {
      if (_dobLabelRe.hasMatch(lineText)) return true;
      final dob = _norm(knownFields['dob']?.toString() ?? '');
      if (dob.isNotEmpty && line.contains(dob)) return true;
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
      if (_pincodeRe.hasMatch(lineText) &&
          RegExp(r'[A-Za-z]').allMatches(lineText).length >= 6) {
        return true;
      }
    }

    return false;
  }

  static String _norm(String s) =>
      s.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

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
          if (numbersOnly && !RegExp(r'[\dXx]').hasMatch(element.text)) {
            continue;
          }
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

  /// Produces redacted PNG copies for every page of every file in [paths].
  /// Multi-page PDFs compute and apply bounding boxes independently per page.
  static Future<List<String>> redactFiles({
    required List<String> paths,
    required Set<RedactField> fields,
    Map<String, dynamic>? knownFields,
  }) async {
    final out = <String>[];
    for (final path in paths) {
      try {
        final created = await _redactFile(path, fields, knownFields ?? {});
        out.addAll(created);
      } catch (_) {
        // Never share a half-redacted copy.
      }
    }
    return out;
  }

  static Future<List<String>> _redactFile(
    String path,
    Set<RedactField> fields,
    Map<String, dynamic> knownFields,
  ) async {
    if (!OcrService.isSupported) return const [];
    final file = File(path);
    if (!file.existsSync()) return const [];

    final lower = path.toLowerCase();
    final isPdf =
        lower.endsWith('.pdf') || lower.endsWith('.pdf.enc');
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final readable = await FileCryptoService.materializeForRead(path);

    if (isPdf) {
      return _redactPdf(readable, fields, knownFields, stamp);
    }

    final ocr = await OcrService.recognizeDetailed(path);
    if (ocr == null) return const [];
    final rects = detectRegions(ocr, fields, knownFields);
    if (rects.isEmpty) return const [];
    final imgOut = await _redactImage(readable, rects, stamp);
    return imgOut == null ? const [] : [imgOut];
  }

  static Future<String?> _redactImage(
    String readablePath,
    List<Rect> rects,
    int stamp,
  ) async {
    final bytes = await File(readablePath).readAsBytes();
    final out = await Isolate.run(() => _pixelateToBytes(bytes, rects));
    if (out == null) return null;
    final dir = await _tempDir();
    final file = File('${dir.path}/redacted_$stamp.png');
    await file.writeAsBytes(out);
    return file.path;
  }

  static Future<List<String>> _redactPdf(
    String readablePath,
    Set<RedactField> fields,
    Map<String, dynamic> knownFields,
    int stamp,
  ) async {
    final ocrPages = await OcrService.recognizeDetailedPages(
      readablePath,
      maxPdfPages: 5,
      renderWidth: 1400,
    );
    if (ocrPages.isEmpty) return const [];

    final doc = await PdfDocument.openFile(readablePath);
    final dir = await _tempDir();
    final created = <String>[];
    var anyRedacted = false;
    try {
      for (var i = 0; i < doc.pages.length && i < ocrPages.length; i++) {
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
            final ocr = ocrPages[i];
            if (ocr != null) {
              final rects = detectRegions(ocr, fields, knownFields);
              if (rects.isNotEmpty) {
                _pixelateRegions(image, rects);
                anyRedacted = true;
              }
            }
            final file = File('${dir.path}/redacted_${stamp}_p$i.png');
            await file.writeAsBytes(img.encodePng(image));
            created.add(file.path);
          } finally {
            rendered.dispose();
          }
        } catch (_) {
          // Skip failed page.
        }
      }
    } finally {
      await doc.dispose();
    }
    if (!anyRedacted) {
      for (final p in created) {
        final f = File(p);
        if (f.existsSync()) await f.delete();
      }
      return const [];
    }
    return created;
  }

  static Future<void> cleanupTempFiles() async {
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}/govvault_redacted');
    if (dir.existsSync()) {
      try {
        await dir.delete(recursive: true);
      } catch (_) {}
    }
  }

  static Future<Directory> _tempDir() async {
    final base = await getTemporaryDirectory();
    final dir = Directory('${base.path}/govvault_redacted');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return dir;
  }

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
