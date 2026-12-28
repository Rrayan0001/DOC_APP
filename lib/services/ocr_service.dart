import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:pdfrx/pdfrx.dart';

import 'file_crypto_service.dart';

/// On-device OCR for stored documents (transparently decrypts `.enc` vault files).
class OcrService {
  OcrService._();

  static bool get isSupported => Platform.isAndroid || Platform.isIOS;

  static const _imageExtensions = [
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.heic',
    '.bmp',
    '.gif',
  ];

  static String _logicalExt(String path) {
    var lower = path.toLowerCase();
    if (lower.endsWith('.enc')) {
      lower = lower.substring(0, lower.length - 4);
    }
    return lower;
  }

  /// Returns concatenated raw OCR text for [filePath], or null when unsupported.
  static Future<String?> extractText(
    String filePath, {
    int maxPdfPages = 5,
    int renderWidth = 1400,
  }) async {
    if (!isSupported) {
      throw UnsupportedError('OCR is only available on iOS and Android');
    }
    final file = File(filePath);
    if (!file.existsSync()) return null;

    final readable = await FileCryptoService.materializeForRead(filePath);
    final ext = _logicalExt(filePath);
    if (ext.endsWith('.pdf')) {
      return _extractPdfText(readable, maxPdfPages, renderWidth);
    }
    if (_imageExtensions.any(ext.endsWith)) {
      return _recognize(InputImage.fromFilePath(readable));
    }
    return null;
  }

  /// Returns the full [RecognizedText] (with element bounding boxes) for the
  /// first OCR-able page.
  static Future<RecognizedText?> recognizeDetailed(
    String filePath, {
    int renderWidth = 1400,
  }) async {
    final pages = await recognizeDetailedPages(
      filePath,
      maxPdfPages: 1,
      renderWidth: renderWidth,
    );
    return pages.isEmpty ? null : pages.first;
  }

  /// Returns one [RecognizedText] per page (up to [maxPdfPages] for PDFs).
  /// Used by [RedactionService] so multi-page PDFs get accurate per-page boxes.
  static Future<List<RecognizedText?>> recognizeDetailedPages(
    String filePath, {
    int maxPdfPages = 5,
    int renderWidth = 1400,
  }) async {
    if (!isSupported) return const [];
    final file = File(filePath);
    if (!file.existsSync()) return const [];

    final readable = await FileCryptoService.materializeForRead(filePath);
    final ext = _logicalExt(filePath);
    try {
      if (ext.endsWith('.pdf')) {
        final doc = await PdfDocument.openFile(readable);
        final out = <RecognizedText?>[];
        try {
          for (var i = 0; i < doc.pages.length && i < maxPdfPages; i++) {
            final page = doc.pages[i];
            try {
              await page.ensureLoaded();
              final aspect = page.height / page.width;
              final rendered = await page.render(
                fullWidth: renderWidth.toDouble(),
                fullHeight: (renderWidth * aspect).round().toDouble(),
              );
              if (rendered == null) {
                out.add(null);
                continue;
              }
              try {
                out.add(
                  await _recognizeDetailed(
                    InputImage.fromBitmap(
                      bitmap: rendered.pixels,
                      width: rendered.width,
                      height: rendered.height,
                    ),
                  ),
                );
              } finally {
                rendered.dispose();
              }
            } catch (_) {
              out.add(null);
            }
          }
        } finally {
          await doc.dispose();
        }
        return out;
      }
      if (_imageExtensions.any(ext.endsWith)) {
        final r = await _recognizeDetailed(InputImage.fromFilePath(readable));
        return [r];
      }
    } catch (_) {
      return const [];
    }
    return const [];
  }

  static Future<RecognizedText?> _recognizeDetailed(
    InputImage inputImage,
  ) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(inputImage);
      if (result.text.trim().length >= 30 || !Platform.isAndroid) {
        return result;
      }
      final devanagari = TextRecognizer(
        script: TextRecognitionScript.devanagiri,
      );
      try {
        final alt = await devanagari.processImage(inputImage);
        return alt.text.trim().length > result.text.trim().length
            ? alt
            : result;
      } finally {
        devanagari.close();
      }
    } catch (_) {
      return null;
    } finally {
      recognizer.close();
    }
  }

  static Future<String?> _extractPdfText(
    String readablePath,
    int maxPages,
    int renderWidth,
  ) async {
    final doc = await PdfDocument.openFile(readablePath);
    final buffer = StringBuffer();
    try {
      final pages = doc.pages.take(maxPages);
      for (final page in pages) {
        try {
          await page.ensureLoaded();
          final aspect = page.height / page.width;
          final w = renderWidth;
          final h = (renderWidth * aspect).round();
          final rendered = await page.render(
            fullWidth: w.toDouble(),
            fullHeight: h.toDouble(),
          );
          if (rendered == null) continue;
          try {
            final text = await _recognize(
              InputImage.fromBitmap(
                bitmap: rendered.pixels,
                width: rendered.width,
                height: rendered.height,
              ),
            );
            if (text != null && text.trim().isNotEmpty) {
              buffer.writeln(text.trim());
            }
          } finally {
            rendered.dispose();
          }
        } catch (_) {
          // skip page
        }
      }
    } finally {
      await doc.dispose();
    }
    final text = buffer.toString().trim();
    return text.isEmpty ? null : text;
  }

  static Future<String?> _recognize(InputImage inputImage) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(inputImage);
      final text = result.text.trim();
      if (text.length >= 30 || !Platform.isAndroid) {
        return text.isEmpty ? null : text;
      }
      final devanagari = TextRecognizer(
        script: TextRecognitionScript.devanagiri,
      );
      try {
        final alt = await devanagari.processImage(inputImage);
        return alt.text.trim().isEmpty ? text : alt.text.trim();
      } finally {
        devanagari.close();
      }
    } finally {
      recognizer.close();
    }
  }
}
