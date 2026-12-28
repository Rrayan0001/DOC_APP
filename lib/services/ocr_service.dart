import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:pdfrx/pdfrx.dart';

/// On-device OCR for stored documents.
///
/// Images are passed straight to ML Kit; PDFs are rendered page-by-page with
/// pdfrx (BGRA8888 bitmaps) and fed to the recognizer. Everything runs fully
/// offline. Only supported on iOS and Android (ML Kit is a mobile API).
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

  /// Returns the concatenated raw OCR text for [filePath], or null when the
  /// file type is not OCR-able. Throws [UnsupportedError] off mobile platforms.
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

    final ext = filePath.toLowerCase();
    if (ext.endsWith('.pdf')) {
      return _extractPdfText(filePath, maxPdfPages, renderWidth);
    }
    if (_imageExtensions.any(ext.endsWith)) {
      return _recognize(InputImage.fromFilePath(filePath));
    }
    return null;
  }

  /// Like [extractText] but returns the full [RecognizedText] (with element
  /// bounding boxes) for the FIRST OCR-able page, used for redaction overlays.
  /// Returns null when the file type is not OCR-able or recognition fails.
  static Future<RecognizedText?> recognizeDetailed(
    String filePath, {
    int renderWidth = 1400,
  }) async {
    if (!isSupported) return null;
    final file = File(filePath);
    if (!file.existsSync()) return null;

    final ext = filePath.toLowerCase();
    try {
      if (ext.endsWith('.pdf')) {
        final doc = await PdfDocument.openFile(filePath);
        try {
          final page = doc.pages.isEmpty ? null : doc.pages.first;
          if (page == null) return null;
          await page.ensureLoaded();
          final aspect = page.height / page.width;
          final rendered = await page.render(
            fullWidth: renderWidth.toDouble(),
            fullHeight: (renderWidth * aspect).round().toDouble(),
          );
          if (rendered == null) return null;
          try {
            return await _recognizeDetailed(
              InputImage.fromBitmap(
                bitmap: rendered.pixels,
                width: rendered.width,
                height: rendered.height,
              ),
            );
          } finally {
            rendered.dispose();
          }
        } finally {
          await doc.dispose();
        }
      }
      if (_imageExtensions.any(ext.endsWith)) {
        return await _recognizeDetailed(InputImage.fromFilePath(filePath));
      }
    } catch (_) {
      return null;
    }
    return null;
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
      // Bilingual documents: retry with the Devanagari model on Android.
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
    String filePath,
    int maxPages,
    int renderWidth,
  ) async {
    final doc = await PdfDocument.openFile(filePath);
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
      if (text.length >= 30 || !Platform.isAndroid)
        return text.isEmpty ? null : text;

      // Aadhaar-type cards are frequently bilingual. If Latin produced almost
      // nothing, give the Devanagari model a shot (Android bundles it via the
      // app-level Gradle dependency).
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
