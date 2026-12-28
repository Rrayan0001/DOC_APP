import 'package:flutter_test/flutter_test.dart';
import 'package:gov_vault/services/document_parser.dart';

void main() {
  test('extracts PAN, name, dob', () {
    const text = '''
INCOME TAX DEPARTMENT
GOVT. OF INDIA
PERMANENT ACCOUNT NUMBER CARD
Name: RAHUL KUMAR SHARMA
Father's Name: SURESH SHARMA
Date of Birth: 12/04/1992
PAN: ABCDE1234F
''';
    final f = DocumentParser.parse(text);
    expect(f['documentType'], 'PAN');
    expect(f['name'], 'Rahul Kumar Sharma');
    expect(f['dob'], '12/04/1992');
    expect(f['pan'], 'ABCDE1234F');
  });

  test('extracts Aadhaar with checksum', () {
    const text = '''
UNIQUE IDENTIFICATION AUTHORITY OF INDIA
Name: PRIYA VERMA
DOB: 23/09/1988
Aadhaar: 1234 5678 9011
Address: 42 MG Road, Bengaluru 560001
''';
    final f = DocumentParser.parse(text);
    expect(f['documentType'], 'Aadhaar');
    expect(f['aadhaar'], '1234 5678 9011');
    expect(f['name'], 'Priya Verma');
    expect(f['dob'], '23/09/1988');
    expect(f['address'], contains('MG Road'));
  });

  test('detects passport', () {
    const text = '''
REPUBLIC OF INDIA
PASSPORT
Name: ARJUN MEHTA
Date of Birth: 01/01/1990
Passport No: A1234567
Date of Issue: 15/06/2018
Valid Till: 14/06/2028
''';
    final f = DocumentParser.parse(text);
    expect(f['documentType'], 'Passport');
    expect(f['passport'], 'A1234567');
    expect(f['issueDate'], '15/06/2018');
    expect(f['expiry'], '14/06/2028');
  });

  group('Credit & Debit Cards', () {
    test('SBI credit card never becomes Aadhaar and ignores bank boilerplate name', () {
      const text = '''
STATE BANK OF INDIA
SBI CARD
SIMPLYSAVE
PLATINUM
4111  1111  1111  1111
VALID THRU 08/29
ROHIT VERMA
VISA
AUTHORISED SIGNATURE
NOT VALID FOR PAYMENT
1111 482
''';
      final f = DocumentParser.parse(text, titleHint: 'SBI Credit Card');
      expect(f['documentType'], 'Credit Card');
      expect(f['aadhaar'], isNull);
      expect(f['cardNumber'], '4111 1111 1111 1111');
      expect(f['cardBrand'], 'Visa');
      expect(f['expiry'], '08/29');
      expect(f['name'], 'Rohit Verma');
      expect(f['cvv'], '482');
      expect(DocumentParser.categoryForType(f['documentType'] as String?), 'Cards');
    });

    test('multi-line card number with OCR digit lookalikes still parses', () {
      const text = '''
SBI Credit Card
55OO
O517
9812
3457
VALID
THRU
11/28
PRIYA NAIR
''';
      // 5500 0517 9812 3457 fails or passes Luhn — either way must stay Credit Card,
      // never Aadhaar, and never set bank boilerplate as name.
      final f = DocumentParser.parse(text, titleHint: 'SBI Credit Card');
      expect(f['documentType'], 'Credit Card');
      expect(f['aadhaar'], isNull);
      expect(f['name'], 'Priya Nair');
      expect(f['expiry'], '11/28');
    });

    test('noisy SBI card number does not leak into Aadhaar field', () {
      const text = '''
SBI CARD
4532 8910 2234 5679
CREDIT CARD
09/30
CVV
739
''';
      final f = DocumentParser.parse(text, titleHint: 'My SBI Card');
      expect(f['documentType'], 'Credit Card');
      expect(f['aadhaar'], isNull);
      expect(f['cardNumber'], '4532 8910 2234 5679');
      expect(f['cardBrand'], 'Visa');
      expect(f['cvv'], '739');
      expect(f['expiry'], '09/30');
    });

    test('unlabeled 3-digit CVV next to signature strip is detected', () {
      const text = '''
CREDIT CARD
4111 1111 1111 1111
AUTHORIZED SIGNATURE
904
TOLL FREE 1800 180 1290
''';
      final f = DocumentParser.parse(text);
      expect(f['cvv'], '904');
      expect(f['aadhaar'], isNull);
    });

    test('OCR-garbled CW label detects CVV', () {
      const text = '''
HDFC BANK
DEBIT CARD
5105 1051 0510 5100
CW: 615
''';
      final f = DocumentParser.parse(text);
      expect(f['documentType'], 'Debit Card');
      expect(f['cardBrand'], 'Mastercard');
      expect(f['cvv'], '615');
      expect(f['aadhaar'], isNull);
    });

    test('categoryForType maps Cards, Tax, Vehicle, ID properly', () {
      expect(DocumentParser.categoryForType('Credit Card'), 'Cards');
      expect(DocumentParser.categoryForType('Debit Card'), 'Cards');
      expect(DocumentParser.categoryForType('Tax Return'), 'Tax');
      expect(DocumentParser.categoryForType('Driving Licence'), 'Vehicle');
      expect(DocumentParser.categoryForType('Aadhaar'), 'ID');
      expect(DocumentParser.categoryForType('PAN'), 'ID');
      expect(DocumentParser.categoryForType('Passport'), 'ID');
    });

    test('random 12-digit number without Aadhaar context is ignored', () {
      const text = '''
INVOICE RECEIPT
REF NO 9999 8888 7777
THANK YOU
''';
      final f = DocumentParser.parse(text);
      expect(f['aadhaar'], isNull);
    });
  });
}
