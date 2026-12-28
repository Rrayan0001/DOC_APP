import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gov_vault/services/image_quality_service.dart';
import 'package:image/image.dart' as img;

void main() {
  ScanQuality quality({
    required double blurVariance,
    required double meanLuma,
    required double glareRatio,
    required double contrast,
    bool decodable = true,
  }) {
    return ScanQuality(
      blurVariance: blurVariance,
      meanLuma: meanLuma,
      glareRatio: glareRatio,
      contrast: contrast,
      decodable: decodable,
    );
  }

  group('ScanQuality thresholds', () {
    test('good scan passes all checks', () {
      final q = quality(
        blurVariance: 500,
        meanLuma: 140,
        glareRatio: 0.02,
        contrast: 60,
      );
      expect(q.ok, isTrue);
      expect(q.issue, isNull);
    });

    test('blurry scan fails with blur issue', () {
      final q = quality(
        blurVariance: 10,
        meanLuma: 140,
        glareRatio: 0.02,
        contrast: 60,
      );
      expect(q.tooBlurry, isTrue);
      expect(q.ok, isFalse);
      expect(q.issue, 'Photo looks blurry');
    });

    test('dark scan fails with darkness issue', () {
      final q = quality(
        blurVariance: 500,
        meanLuma: 30,
        glareRatio: 0.02,
        contrast: 60,
      );
      expect(q.tooDark, isTrue);
      expect(q.issue, 'Photo is too dark');
    });

    test('glary scan fails with glare issue', () {
      final q = quality(
        blurVariance: 500,
        meanLuma: 140,
        glareRatio: 0.30,
        contrast: 60,
      );
      expect(q.tooGlary, isTrue);
      expect(q.issue, 'Too much glare on the document');
    });

    test('flat low-contrast scan fails', () {
      final q = quality(
        blurVariance: 500,
        meanLuma: 140,
        glareRatio: 0.02,
        contrast: 10,
      );
      expect(q.tooFlat, isTrue);
      expect(q.issue, 'Photo looks low-contrast');
    });

    test('undecodable files are not flagged as bad captures', () {
      final q = quality(
        blurVariance: 999,
        meanLuma: 128,
        glareRatio: 0,
        contrast: 99,
        decodable: false,
      );
      expect(q.ok, isTrue);
      expect(q.issue, isNull);
    });
  });

  group('analyzeSync on synthetic images', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('govvault_qtest');
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    File writePng(img.Image image) {
      final file = File(
        '${tempDir.path}/img_${DateTime.now().microsecondsSinceEpoch}.png',
      );
      file.writeAsBytesSync(img.encodePng(image));
      return file;
    }

    test('noisy image counts as a good capture', () {
      final random = Random(42);
      final image = img.Image(width: 300, height: 300);
      for (var y = 0; y < 300; y++) {
        for (var x = 0; x < 300; x++) {
          final v = 100 + random.nextInt(100);
          image.setPixelRgb(x, y, v, v, v);
        }
      }
      final q = ImageQualityService.analyzeSync(writePng(image).path);
      expect(q.decodable, isTrue);
      expect(q.tooBlurry, isFalse, reason: 'noise has high Laplacian variance');
      expect(q.tooFlat, isFalse, reason: 'noise has high contrast');
      expect(q.tooDark, isFalse);
      expect(q.ok, isTrue);
    });

    test('flat gray image is flagged as blurry and low-contrast', () {
      final image = img.Image(width: 300, height: 300);
      img.fill(image, color: img.ColorRgb8(128, 128, 128));
      final q = ImageQualityService.analyzeSync(writePng(image).path);
      expect(q.tooBlurry, isTrue);
      expect(q.tooFlat, isTrue);
      expect(q.ok, isFalse);
    });

    test('dark image is flagged as too dark', () {
      final random = Random(7);
      final image = img.Image(width: 300, height: 300);
      for (var y = 0; y < 300; y++) {
        for (var x = 0; x < 300; x++) {
          final v = random.nextInt(25);
          image.setPixelRgb(x, y, v, v, v);
        }
      }
      final q = ImageQualityService.analyzeSync(writePng(image).path);
      expect(q.tooDark, isTrue);
      expect(q.ok, isFalse);
    });

    test('missing file reports undecodable (never blocks the user)', () {
      final q = ImageQualityService.analyzeSync('${tempDir.path}/nope.png');
      expect(q.decodable, isFalse);
      expect(q.ok, isTrue);
    });
  });
}
