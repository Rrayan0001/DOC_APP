import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:image/image.dart' as img;

/// Result of analysing a scanned/photographed document.
class ScanQuality {
  const ScanQuality({
    required this.blurVariance,
    required this.meanLuma,
    required this.glareRatio,
    required this.contrast,
    required this.decodable,
  });

  /// Laplacian variance — low means blurry.
  final double blurVariance;
  final double meanLuma;
  final double glareRatio;
  final double contrast;
  final bool decodable;

  static const blurThreshold = 40.0;
  static const darkThreshold = 60.0;
  static const glareThreshold = 0.18;
  static const contrastThreshold = 28.0;

  bool get tooBlurry => blurVariance < blurThreshold;
  bool get tooDark => meanLuma < darkThreshold;
  bool get tooGlary => glareRatio > glareThreshold;
  bool get tooFlat => contrast < contrastThreshold;

  bool get ok => !tooBlurry && !tooDark && !tooGlary && !tooFlat;

  /// Short human-readable description of the first problem found.
  String? get issue {
    if (!decodable) return null;
    if (tooBlurry) return 'Photo looks blurry';
    if (tooDark) return 'Photo is too dark';
    if (tooGlary) return 'Too much glare on the document';
    if (tooFlat) return 'Photo looks low-contrast';
    return null;
  }
}

/// Pure-Dart CV quality gate for captured documents. Runs fully offline on a
/// background isolate: blur via Laplacian variance, plus brightness, glare
/// and contrast checks on a downscaled grayscale copy.
class ImageQualityService {
  ImageQualityService._();

  static Future<ScanQuality> analyze(String filePath) {
    return Isolate.run(() => analyzeSync(filePath));
  }

  /// Synchronous version — call from an isolate.
  static ScanQuality analyzeSync(String filePath) {
    try {
      final bytes = File(filePath).readAsBytesSync();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        return const ScanQuality(
          blurVariance: 999,
          meanLuma: 128,
          glareRatio: 0,
          contrast: 99,
          decodable: false,
        );
      }
      final small = decoded.width > 256
          ? img.copyResize(decoded, width: 256)
          : decoded;
      final gray = img.grayscale(small);

      final w = gray.width;
      final h = gray.height;
      final luma = List<double>.filled(w * h, 0);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          luma[y * w + x] = gray.getPixel(x, y).r.toDouble();
        }
      }

      // Mean + contrast (std-dev).
      var sum = 0.0;
      for (final v in luma) {
        sum += v;
      }
      final mean = sum / luma.length;
      var sq = 0.0;
      for (final v in luma) {
        sq += (v - mean) * (v - mean);
      }
      final stdDev = sqrt(sq / luma.length);

      // Glare: fraction of near-white pixels.
      var glareCount = 0;
      for (final v in luma) {
        if (v >= 245) glareCount++;
      }
      final glareRatio = glareCount / luma.length;

      // Laplacian variance for blur.
      var lapSum = 0.0;
      var lapSqSum = 0.0;
      var count = 0;
      for (var y = 1; y < h - 1; y++) {
        for (var x = 1; x < w - 1; x++) {
          final c = luma[y * w + x];
          final lap =
              4 * c -
              luma[(y - 1) * w + x] -
              luma[(y + 1) * w + x] -
              luma[y * w + x - 1] -
              luma[y * w + x + 1];
          lapSum += lap;
          lapSqSum += lap * lap;
          count++;
        }
      }
      final lapMean = count > 0 ? lapSum / count : 0.0;
      final lapVar = count > 0 ? lapSqSum / count - lapMean * lapMean : 0.0;

      return ScanQuality(
        blurVariance: lapVar,
        meanLuma: mean,
        glareRatio: glareRatio,
        contrast: stdDev,
        decodable: true,
      );
    } catch (_) {
      return const ScanQuality(
        blurVariance: 999,
        meanLuma: 128,
        glareRatio: 0,
        contrast: 99,
        decodable: false,
      );
    }
  }
}
