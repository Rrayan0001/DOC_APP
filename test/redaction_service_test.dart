import 'package:flutter_test/flutter_test.dart';
import 'package:gov_vault/services/redaction_service.dart';

void main() {
  final known = <String, dynamic>{
    'name': 'Rahul Sharma',
    'dob': '15/08/1990',
    'address': '12 MG Road, Bangalore 560001 Karnataka',
  };

  group('RedactionService.lineShouldRedact — numbers', () {
    final fields = {RedactField.numbers};

    test('full Aadhaar number', () {
      expect(
        RedactionService.lineShouldRedact(
          'Aadhaar 2345 6789 0123',
          fields,
          known,
        ),
        isTrue,
      );
    });

    test('masked Aadhaar pattern', () {
      expect(
        RedactionService.lineShouldRedact('XXXX XXXX 1234', fields, known),
        isTrue,
      );
    });

    test('PAN number', () {
      expect(
        RedactionService.lineShouldRedact(
          'Permanent Acct: ABCDE1234F',
          fields,
          known,
        ),
        isTrue,
      );
    });

    test('long card number run', () {
      expect(
        RedactionService.lineShouldRedact(
          'Card 4111 1111 1111 1111',
          fields,
          known,
        ),
        isTrue,
      );
    });

    test('CVV label line', () {
      expect(
        RedactionService.lineShouldRedact('CVV : 123', fields, known),
        isTrue,
      );
    });

    test('passport number', () {
      expect(
        RedactionService.lineShouldRedact('Passport Z1234567', fields, known),
        isTrue,
      );
    });

    test('plain text is not flagged', () {
      expect(
        RedactionService.lineShouldRedact('Government of India', fields, known),
        isFalse,
      );
      expect(
        RedactionService.lineShouldRedact('Address: 12 MG Road', fields, known),
        isFalse,
      );
    });
  });

  group('RedactionService.lineShouldRedact — dob / name / address', () {
    test('DOB label line', () {
      expect(
        RedactionService.lineShouldRedact('DOB : 15/08/1990', {
          RedactField.dob,
        }, known),
        isTrue,
      );
    });

    test('DOB matched despite dd/mm vs d/m formatting', () {
      expect(
        RedactionService.lineShouldRedact('Born: 15/8/1990', {
          RedactField.dob,
        }, known),
        isTrue,
      );
    });

    test('a different day is not treated as the DOB', () {
      expect(
        RedactionService.lineShouldRedact('Born: 5/8/1990', {
          RedactField.dob,
        }, known),
        isFalse,
      );
    });

    test('random date is not DOB when digits differ', () {
      expect(
        RedactionService.lineShouldRedact('Issued 02/03/2011', {
          RedactField.dob,
        }, known),
        isFalse,
      );
    });

    test('known name is matched case-insensitively', () {
      expect(
        RedactionService.lineShouldRedact('Name: RAHUL SHARMA', {
          RedactField.name,
        }, known),
        isTrue,
      );
    });

    test('unknown name line is not flagged', () {
      expect(
        RedactionService.lineShouldRedact('Name: Some Other Person', {
          RedactField.name,
        }, known),
        isFalse,
      );
    });

    test('pincode-only line counts as address', () {
      expect(
        RedactionService.lineShouldRedact('Bangalore Karnataka 560001', {
          RedactField.address,
        }, known),
        isTrue,
      );
    });

    test('address token overlap works', () {
      expect(
        RedactionService.lineShouldRedact('Residence: mg road bangalore', {
          RedactField.address,
        }, known),
        isTrue,
      );
    });

    test('empty line is never flagged', () {
      for (final f in RedactField.values) {
        expect(RedactionService.lineShouldRedact('', {f}, known), isFalse);
      }
    });
  });
}
