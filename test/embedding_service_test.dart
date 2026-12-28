import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gov_vault/services/embedding_service.dart';

void main() {
  group('EmbeddingService.docText', () {
    test('combines title, category, fields and OCR text', () {
      final text = EmbeddingService.docText({
        'title': 'PAN Card',
        'category': 'ID',
        'fields': {'name': 'Rahul Sharma', 'pan': 'ABCDE1234F'},
        'ocrText': 'INCOME TAX DEPARTMENT GOVT OF INDIA',
      });
      expect(text, contains('PAN Card'));
      expect(text, contains('ID'));
      expect(text, contains('Rahul Sharma'));
      expect(text, contains('ABCDE1234F'));
      expect(text, contains('INCOME TAX DEPARTMENT'));
    });

    test('truncates long OCR text to 500 chars', () {
      final text = EmbeddingService.docText({
        'title': 'Doc',
        'ocrText': 'x' * 2000,
      });
      expect(text.contains('x' * 600), isFalse);
    });

    test('handles missing keys gracefully', () {
      final text = EmbeddingService.docText({});
      expect(text, isNotNull);
    });
  });

  group('EmbeddingService.cosine', () {
    test('identical vectors → 1', () {
      final v = Float32List.fromList([1, 2, 3]);
      expect(EmbeddingService.cosine(v, v), closeTo(1.0, 1e-6));
    });

    test('orthogonal vectors → 0', () {
      final a = Float32List.fromList([1, 0]);
      final b = Float32List.fromList([0, 1]);
      expect(EmbeddingService.cosine(a, b), closeTo(0.0, 1e-6));
    });

    test('opposite vectors → -1', () {
      final a = Float32List.fromList([1, 0]);
      final b = Float32List.fromList([-1, 0]);
      expect(EmbeddingService.cosine(a, b), closeTo(-1.0, 1e-6));
    });

    test('length mismatch → 0', () {
      final a = Float32List.fromList([1, 2, 3]);
      final b = Float32List.fromList([1, 2]);
      expect(EmbeddingService.cosine(a, b), 0);
    });
  });

  group('EmbeddingService encode/decode', () {
    test('round-trips a Float32List through base64', () {
      final v = Float32List.fromList([0.25, -0.5, 3.75, 1e-8]);
      final stored = EmbeddingService.encodeEmbedding(v);
      final decoded = EmbeddingService.decodeEmbedding(stored);
      expect(decoded, isNotNull);
      for (var i = 0; i < v.length; i++) {
        expect(decoded![i], closeTo(v[i], 1e-9));
      }
    });

    test('decodeEmbedding rejects junk', () {
      expect(EmbeddingService.decodeEmbedding(null), isNull);
      expect(EmbeddingService.decodeEmbedding(42), isNull);
      expect(EmbeddingService.decodeEmbedding('!!!not-base64!!!'), isNull);
      expect(EmbeddingService.decodeEmbedding(''), isNull);
    });
  });
}
