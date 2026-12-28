/// Pure-Dart extraction of structured fields from raw OCR text.
class DocumentParser {
  DocumentParser._();

  static final _dateRe = RegExp(
    r'\b(\d{1,2})\s*[\/\-\.]\s*(\d{1,2})\s*[\/\-\.]\s*(\d{2,4})\b',
  );
  // Card expiry style: MM/YY, MM/YYYY, MM-YY (allowing spaces around separator).
  static final _shortDateRe = RegExp(r'\b(0?[1-9]|1[0-2])\s*[\/\-]\s*(\d{2,4})\b');
  // 13-19 digit/lookalike runs across spaces, dashes, dots, or single newlines.
  static final _cardCandidateRe = RegExp(
    r'(?<![\dA-Za-z])(?:[0-9OoIl|SBZG][\s\-\.]*){13,18}[0-9OoIl|SBZG](?![\dA-Za-z])',
  );
  // Strict grouped card pattern (e.g. 4321 8765 1234 5678, possibly multi-line).
  static final _groupedCardRe = RegExp(
    r'(?<!\d)(\d{4})[\s\-\.]+(\d{4})[\s\-\.]+(\d{4})[\s\-\.]+(\d{3,4})(?!\d)',
  );
  static final _maskedCardRe = RegExp(
    r'(?:[X\*x]{4}[\s\-\.]+){2,3}(\d{4})\b',
  );

  static final _panRegex = RegExp(r'\b([A-Z]{5}[0-9]{4}[A-Z])\b');
  static final _aadhaarRe = RegExp(r'(?<!\d)(\d{4})[\s\-]?(\d{4})[\s\-]?(\d{4})(?!\d)');
  static final _passportRe = RegExp(r'\b([A-Z][0-9]{7})\b');
  static final _cvvLabelRe = RegExp(
    r'(?:CVV2?|CVC2?|CID|CSC|CVN|C\s?W2?|CW2?|SECURITY\s*CODE|CARD\s*CODE|VERIFICATION\s*(?:CODE|VALUE))\s*[:#\-]?\s*[\r\n]?\s*(\d{3,4})\b',
    caseSensitive: false,
  );
  static final _cvvStandaloneRe = RegExp(r'(?<!\d)(\d{3,4})(?!\d)');

  static final _docKeywords = <String, List<String>>{
    'Aadhaar': [
      'AADHAAR',
      'AADHAR',
      'UNIQUE IDENTIFICATION AUTHORITY',
      'UIDAI',
      'MERA AADHAAR',
      'ENROLMENT NO',
    ],
    'PAN': [
      'PERMANENT ACCOUNT NUMBER',
      'INCOME TAX DEPARTMENT',
      'GOVT. OF INDIA',
      'PAN CARD',
    ],
    'Passport': ['PASSPORT', 'REPUBLIC OF INDIA', 'TYPE P', 'COUNTRY CODE IND'],
    'Voter ID': ['ELECTION COMMISSION', 'ELECTOR', 'VOTER', 'EPIC'],
    'Driving Licence': [
      'DRIVING LICENCE',
      'DRIVING LICENSE',
      'TRANSPORT',
      'RTO',
      'DL NO',
      'LICENCE TO DRIVE',
      'MOTOR VEHICLES',
    ],
    'Credit Card': [
      'CREDIT CARD',
      'CREDIT',
      'SBI CARD',
      'SIMPLYSAVE',
      'SIMPLYCLICK',
      'CASHBACK',
      'ELITE',
      'PRIME',
      'AURUM',
      'OCTANE',
      'IRCTC',
      'PLATINUM',
      'SIGNATURE',
      'INFINITE',
      'TITANIUM',
      'REGALIA',
      'MILLENNIA',
      'CORAL',
      'RUBYX',
      'SAPPHIRO',
      'AMAZON PAY',
      'FLIPKART',
      'MAGNUS',
      'ONE CARD',
      'ONECARD',
      'MASTERCARD',
      'MAESTRO',
      'VISA',
      'RUPAY',
      'AMEX',
      'AMERICAN EXPRESS',
      'ICICI',
      'HDFC',
      'AXIS BANK',
      'KOTAK',
      'CITIBANK',
      'SBI',
      'STATE BANK',
      'VALID THRU',
      'VALID THROUGH',
      'MEMBER SINCE',
      'CARDHOLDER',
      'CARD HOLDER',
      'CVV',
      'CVC',
      'AUTHORIZED SIGNATURE',
      'AUTHORISED SIGNATURE',
    ],
    'Debit Card': [
      'DEBIT CARD',
      'DEBIT',
      'ATM CUM DEBIT',
      'INTERNATIONAL DEBIT',
    ],
    'Card': ['CARD', 'MASS CARD', 'MASK CARD', 'NOT VALID FOR PAYMENT'],
    'Tax Return': ['INCOME TAX RETURN', 'ITR', 'FORM 16', 'ACKNOWLEDGEMENT'],
    'Education': [
      'MARKSHEET',
      'MARK SHEET',
      'UNIVERSITY',
      'DEGREE',
      'TRANSCRIPT',
      'DIPLOMA',
      'BOARD OF SECONDARY',
      'CBSE',
      'ICSE',
      'CGPA',
    ],
  };

  /// Boilerplate words that must NEVER be accepted as a person's name.
  static const _nameStopWords = <String>{
    'INDIA',
    'INDIAN',
    'GOVERNMENT',
    'GOVT',
    'REPUBLIC',
    'DEPARTMENT',
    'AUTHORITY',
    'UNIQUE',
    'IDENTIFICATION',
    'AADHAAR',
    'AADHAR',
    'UIDAI',
    'INCOME',
    'TAX',
    'PERMANENT',
    'ACCOUNT',
    'NUMBER',
    'PASSPORT',
    'ELECTION',
    'COMMISSION',
    'ELECTOR',
    'VOTER',
    'IDENTITY',
    'CARD',
    'CREDIT',
    'DEBIT',
    'BANK',
    'STATE',
    'SBI',
    'SBICARD',
    'HDFC',
    'ICICI',
    'AXIS',
    'KOTAK',
    'CITIBANK',
    'HSBC',
    'INDUSIND',
    'YES',
    'BOB',
    'PNB',
    'CANARA',
    'UNION',
    'FEDERAL',
    'RBL',
    'IDFC',
    'FIRST',
    'SCB',
    'STANDARD',
    'CHARTERED',
    'VISA',
    'MASTERCARD',
    'MASTER',
    'MAESTRO',
    'RUPAY',
    'AMEX',
    'AMERICAN',
    'EXPRESS',
    'DISCOVER',
    'DINERS',
    'JCB',
    'PLATINUM',
    'SIGNATURE',
    'INFINITE',
    'TITANIUM',
    'GOLD',
    'SILVER',
    'CLASSIC',
    'WORLD',
    'SELECT',
    'PRIME',
    'ELITE',
    'AURUM',
    'OCTANE',
    'SIMPLYSAVE',
    'SIMPLYCLICK',
    'CASHBACK',
    'REGALIA',
    'MILLENNIA',
    'CORAL',
    'RUBYX',
    'SAPPHIRO',
    'MAGNUS',
    'REWARDS',
    'ADVANTAGE',
    'INTERNATIONAL',
    'DOMESTIC',
    'BUSINESS',
    'CORPORATE',
    'COMMERCIAL',
    'GLOBAL',
    'VALID',
    'THRU',
    'THROUGH',
    'FROM',
    'TILL',
    'UNTIL',
    'EXPIRY',
    'EXPIRES',
    'EXP',
    'MONTH',
    'YEAR',
    'MEMBER',
    'SINCE',
    'HOLDER',
    'CARDHOLDER',
    'AUTHORIZED',
    'AUTHORISED',
    'NOT',
    'FOR',
    'PAYMENT',
    'ONLY',
    'USE',
    'IN',
    'OF',
    'AND',
    'THE',
    'CONTACT',
    'CUSTOMER',
    'CARE',
    'TOLL',
    'FREE',
    'HELPLINE',
    'PHONE',
    'EMAIL',
    'WEBSITE',
    'WWW',
    'HTTP',
    'HTTPS',
    'COM',
    'LIMITED',
    'LTD',
    'PVT',
    'INC',
    'SERVICES',
    'PAYMENTS',
    'TERMS',
    'CONDITIONS',
    'PLEASE',
    'SIGN',
    'HERE',
    'IF',
    'FOUND',
    'RETURN',
    'TO',
    'ISSUE',
    'ISSUED',
    'DATE',
    'BIRTH',
    'DOB',
    'GENDER',
    'MALE',
    'FEMALE',
    'FATHER',
    'MOTHER',
    'SPOUSE',
    'ADDRESS',
    'PIN',
    'CODE',
    'DRIVING',
    'LICENCE',
    'LICENSE',
    'TRANSPORT',
    'MOTOR',
    'VEHICLES',
    'RTO',
    'DL',
    'ELECTRONIC',
    'NFC',
    'CHIP',
    'CVV',
    'CVC',
    'CID',
    'SECURITY',
    'MERA',
    'MERI',
    'PEHCHAN',
    'SARKAR',
    'BHARAT',
    'GOI',
  };

  /// Whether [type] represents a payment card (credit, debit, or generic card).
  static bool isCardType(String? type) {
    if (type == null) return false;
    final t = type.toLowerCase();
    return t.contains('credit') ||
        t.contains('debit') ||
        t == 'card' ||
        t.contains('payment card');
  }

  /// Parses raw OCR text into structured document fields.
  ///
  /// [titleHint] is the user's document title (e.g. "SBI Credit Card") and
  /// improves type classification when OCR misses logo text.
  static Map<String, dynamic> parse(String rawText, {String? titleHint}) {
    final text = rawText.trim();
    final combinedUpper = [
      if (titleHint != null && titleHint.trim().isNotEmpty)
        titleHint.trim().toUpperCase(),
      text.toUpperCase(),
    ].join('\n');
    final upper = text.toUpperCase();
    final lines = text
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();

    final fields = <String, dynamic>{};

    // 1. Detect card number FIRST (with OCR lookalike repair & Luhn validation).
    //    Also detect grouped 4x4 numbers and masked card numbers.
    final cardMatch = _detectCardNumber(text);

    // 2. Detect document type using both OCR text and optional title hint.
    var type = _detectType(upper, titleUpper: titleHint?.toUpperCase());
    if (type == null && cardMatch != null) type = 'Credit Card';
    if (cardMatch != null && (type == 'Aadhaar' || type == 'Indian ID')) {
      // A valid 15-19 digit Luhn card number overrides a weak Aadhaar guess
      // unless strong Aadhaar keywords are actually present.
      if (!upper.contains('AADHAAR') &&
          !upper.contains('UIDAI') &&
          !upper.contains('UNIQUE IDENTIFICATION')) {
        type = _hasDebitHint(combinedUpper) ? 'Debit Card' : 'Credit Card';
      }
    }
    if (type != null) fields['documentType'] = type;

    final isCard = isCardType(type) || cardMatch != null;

    // 3. Card number + brand.
    if (cardMatch != null) {
      fields['cardNumber'] = cardMatch.formatted;
      final brand =
          _detectCardBrand(combinedUpper) ??
          _detectCardBrandFromBin(cardMatch.digits);
      if (brand != null) fields['cardBrand'] = brand;
    } else if (isCard) {
      // Fallback for noisy OCR on known cards: accept unverified 16-digit run
      // or masked card tail rather than leaking digits into Aadhaar/Name.
      final fallbackCard = _detectFallbackCardNumber(text);
      if (fallbackCard != null) {
        fields['cardNumber'] = fallbackCard.formatted;
        final brand =
            _detectCardBrand(combinedUpper) ??
            _detectCardBrandFromBin(fallbackCard.digits);
        if (brand != null) fields['cardBrand'] = brand;
      } else {
        final brand = _detectCardBrand(combinedUpper);
        if (brand != null) fields['cardBrand'] = brand;
      }
    }

    // 4. Government IDs.
    final pan = _panRegex.firstMatch(text)?.group(1);
    if (pan != null && !isCard) {
      fields['pan'] = pan;
    } else if (pan != null && upper.contains('PERMANENT ACCOUNT')) {
      fields['pan'] = pan;
    }

    // NEVER detect Aadhaar on payment cards!
    if (!isCard) {
      final hasAadhaarContext =
          type == 'Aadhaar' ||
          upper.contains('AADHAAR') ||
          upper.contains('AADHAR') ||
          upper.contains('UIDAI') ||
          upper.contains('UNIQUE IDENTIFICATION') ||
          upper.contains('MERA AADHAAR') ||
          (titleHint?.toUpperCase().contains('AADHAAR') ?? false);
      final aadhaar = _detectAadhaar(text, allowUnverified: hasAadhaarContext);
      if (aadhaar != null) {
        fields['aadhaar'] = aadhaar;
        if (type == null && hasAadhaarContext) {
          fields['documentType'] = 'Aadhaar';
        }
      }
    }

    final passport = _passportRe.firstMatch(text)?.group(1);
    if (passport != null && fields['documentType'] == 'Passport') {
      fields['passport'] = passport;
    }

    // 5. Expiry & Issue Date & DOB.
    final dob = _detectDate(text, lines, const [
      'DOB',
      'DATE OF BIRTH',
      'D.O.B',
      'BIRTH',
      'BORN',
    ]);
    if (dob != null && !isCard) fields['dob'] = dob;

    final issue = _detectDate(text, lines, const [
      'ISSUE',
      'ISSUED',
      'DATE OF ISSUE',
    ]);
    if (issue != null) fields['issueDate'] = issue;

    var expiry = isCard
        ? null
        : _detectDate(text, lines, const [
            'VALID',
            'EXPIRY',
            'EXPIRES',
            'VALID UPTO',
            'VALID TILL',
            'VALID UNTIL',
            'EXP',
            'VALID THRU',
            'VALID THROUGH',
          ]);
    expiry ??= _detectShortDate(text, lines, const [
      'VALID THRU',
      'VALID THROUGH',
      'VALID UPTO',
      'VALID TILL',
      'VALID',
      'EXPIRY',
      'EXPIRES',
      'EXP',
      'THRU',
    ]);
    if (expiry == null && isCard) {
      expiry = _detectStandaloneCardExpiry(lines);
    }
    if (expiry != null) fields['expiry'] = expiry;

    // 6. CVV (labeled first, then smart unlabeled card-back extraction).
    final cvv = _detectCvv(
      text,
      lines,
      isCard: isCard,
      cardBrand: fields['cardBrand']?.toString(),
      cardNumber: fields['cardNumber']?.toString(),
      expiry: fields['expiry']?.toString(),
    );
    if (cvv != null) fields['cvv'] = cvv;

    // 7. Name (strict stoplist so bank/card/number junk never becomes name).
    final name = _detectName(lines, isCard: isCard);
    if (name != null) fields['name'] = name;

    // 8. Address (skip on payment cards — cards don't have addresses).
    if (!isCard) {
      final address = _detectAddress(lines);
      if (address != null) fields['address'] = address;
    }

    return fields;
  }

  /// Suggested vault category for a parsed document type.
  static String? categoryForType(String? documentType) {
    if (documentType == null) return null;
    final dt = documentType.toLowerCase();
    if (dt.contains('credit') || dt.contains('debit') || dt == 'card') {
      return 'Cards';
    }
    if (dt.contains('driving')) return 'Vehicle';
    if (dt.contains('aadhaar') ||
        dt.contains('pan') ||
        dt.contains('passport') ||
        dt.contains('voter')) {
      return 'ID';
    }
    if (dt.contains('tax') || dt.contains('itr') || dt.contains('form 16')) {
      return 'Tax';
    }
    if (dt.contains('education')) return 'Education';
    return null;
  }

  // ── Card Number helpers ─────────────────────────────────────────────────────

  static ({String digits, String formatted})? _detectCardNumber(String text) {
    // Pass 1: exact grouped 4x4 / 4x3 runs (handles multi-line card numbers).
    for (final m in _groupedCardRe.allMatches(text)) {
      final raw = '${m.group(1)}${m.group(2)}${m.group(3)}${m.group(4)}';
      if (raw.length >= 15 && raw.length <= 16 && _luhn(raw)) {
        return (digits: raw, formatted: _formatCardDigits(raw));
      }
    }

    // Pass 2: general 13-19 char runs with OCR digit-lookalike normalization.
    for (final m in _cardCandidateRe.allMatches(text)) {
      final raw = m.group(0)!;
      final normalized = _fixOcrDigits(raw);
      if (normalized.length < 15 || normalized.length > 19) continue;
      if (!_luhn(normalized)) continue;
      return (digits: normalized, formatted: _formatCardDigits(normalized));
    }

    // Pass 3: slide a window over stripped digits in multi-line blocks of 4
    // digits (some embossed cards OCR as four separate 4-digit lines).
    final fourDigitLines = text
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim().replaceAll(RegExp(r'[\s\-]'), ''))
        .where((l) => RegExp(r'^[0-9OoIl|SBZG]{4}$').hasMatch(l))
        .map(_fixOcrDigits)
        .toList();
    if (fourDigitLines.length >= 4) {
      for (var i = 0; i <= fourDigitLines.length - 4; i++) {
        final cand =
            fourDigitLines[i] +
            fourDigitLines[i + 1] +
            fourDigitLines[i + 2] +
            fourDigitLines[i + 3];
        if (_luhn(cand)) {
          return (digits: cand, formatted: _formatCardDigits(cand));
        }
      }
    }

    return null;
  }

  static ({String digits, String formatted})? _detectFallbackCardNumber(
    String text,
  ) {
    // Unverified 16-digit grouped number (when OCR misread 1 digit on a known card).
    for (final m in _groupedCardRe.allMatches(text)) {
      final raw = '${m.group(1)}${m.group(2)}${m.group(3)}${m.group(4)}';
      if (raw.length == 16 && !_looksLikeRepeatedPhone(raw)) {
        return (digits: raw, formatted: _formatCardDigits(raw));
      }
    }
    for (final m in _cardCandidateRe.allMatches(text)) {
      final digits = _fixOcrDigits(m.group(0)!);
      if (digits.length == 16 &&
          _detectCardBrandFromBin(digits) != null &&
          !_looksLikeRepeatedPhone(digits)) {
        return (digits: digits, formatted: _formatCardDigits(digits));
      }
    }
    final masked = _maskedCardRe.firstMatch(text.toUpperCase());
    if (masked != null) {
      final tail = masked.group(1)!;
      return (digits: tail, formatted: 'XXXX XXXX XXXX $tail');
    }
    return null;
  }

  static bool _looksLikeRepeatedPhone(String digits) {
    // Toll-free numbers like 18001801290 concatenated with extra digits.
    return digits.startsWith('1800') || digits.startsWith('1860');
  }

  static String _fixOcrDigits(String s) {
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      switch (ch) {
        case 'O':
        case 'o':
          buf.write('0');
        case 'I':
        case 'l':
        case '|':
          buf.write('1');
        case 'Z':
          buf.write('2');
        case 'S':
          buf.write('5');
        case 'G':
          buf.write('6');
        case 'B':
          buf.write('8');
        default:
          final code = ch.codeUnitAt(0);
          if (code >= 48 && code <= 57) buf.write(ch);
      }
    }
    return buf.toString();
  }

  static String _formatCardDigits(String digits) {
    if (digits.length == 15) {
      // Amex 4-6-5 formatting
      return '${digits.substring(0, 4)} ${digits.substring(4, 10)} ${digits.substring(10)}';
    }
    if (digits.length % 4 == 0) {
      final parts = <String>[];
      for (var i = 0; i < digits.length; i += 4) {
        parts.add(digits.substring(i, i + 4));
      }
      return parts.join(' ');
    }
    return digits;
  }

  static bool _luhn(String num) {
    if (num.isEmpty) return false;
    var sum = 0;
    var alt = false;
    for (var i = num.length - 1; i >= 0; i--) {
      var d = num.codeUnitAt(i) - 48;
      if (d < 0 || d > 9) return false;
      if (alt) {
        d *= 2;
        if (d > 9) d -= 9;
      }
      sum += d;
      alt = !alt;
    }
    return sum % 10 == 0;
  }

  static String? _detectCardBrand(String upper) {
    const brands = <String, List<String>>{
      'Visa': ['VISA'],
      'Mastercard': ['MASTERCARD', 'MASTER CARD', 'MASTRO', 'MAESTRO'],
      'RuPay': ['RUPAY', 'RU PAY'],
      'Amex': ['AMEX', 'AMERICAN EXPRESS'],
      'Discover': ['DISCOVER'],
      'Diners': ['DINERS'],
      'JCB': ['JCB'],
    };
    for (final e in brands.entries) {
      if (e.value.any(upper.contains)) return e.key;
    }
    return null;
  }

  static String? _detectCardBrandFromBin(String digits) {
    if (digits.length < 4) return null;
    if (digits.startsWith('4')) return 'Visa';
    if (digits.startsWith('34') || digits.startsWith('37')) return 'Amex';
    final p2 = int.tryParse(digits.substring(0, 2)) ?? 0;
    final p4 = int.tryParse(digits.substring(0, 4)) ?? 0;
    if ((p2 >= 51 && p2 <= 55) || (p4 >= 2221 && p4 <= 2720)) {
      return 'Mastercard';
    }
    if (digits.startsWith('60') ||
        digits.startsWith('6521') ||
        digits.startsWith('6522') ||
        digits.startsWith('508') ||
        digits.startsWith('81') ||
        digits.startsWith('82')) {
      return 'RuPay';
    }
    if (digits.startsWith('6011') || digits.startsWith('65')) return 'Discover';
    if ((p2 == 36 || p2 == 38) ||
        (int.tryParse(digits.substring(0, 3)) ?? 0) >= 300 &&
            (int.tryParse(digits.substring(0, 3)) ?? 0) <= 305) {
      return 'Diners';
    }
    if (digits.startsWith('35')) return 'JCB';
    return null;
  }

  static bool _hasDebitHint(String upper) =>
      upper.contains('DEBIT CARD') || upper.contains('DEBIT');

  // ── Document type ───────────────────────────────────────────────────────────

  static String? _detectType(String upper, {String? titleUpper}) {
    final combined = titleUpper == null || titleUpper.isEmpty
        ? upper
        : '$titleUpper\n$upper';

    // Explicit debit/credit card signals take priority over generic keywords.
    if (combined.contains('DEBIT CARD') ||
        (combined.contains('DEBIT') && combined.contains('CARD'))) {
      return 'Debit Card';
    }
    if (combined.contains('CREDIT CARD') ||
        combined.contains('SBI CARD') ||
        (combined.contains('CREDIT') && combined.contains('CARD'))) {
      return 'Credit Card';
    }

    String? best;
    var bestScore = 0;
    for (final entry in _docKeywords.entries) {
      var score = 0;
      for (final kw in entry.value) {
        if (upper.contains(kw)) score += 2;
        if (titleUpper != null && titleUpper.contains(kw)) score += 3;
      }
      if (score > bestScore) {
        bestScore = score;
        best = entry.key;
      }
    }
    if (best == null && upper.contains('INDIA')) best = 'Indian ID';
    return best;
  }

  // ── Aadhaar ─────────────────────────────────────────────────────────────────

  static String? _detectAadhaar(String text, {required bool allowUnverified}) {
    for (final m in _aadhaarRe.allMatches(text)) {
      final digits = m.group(1)! + m.group(2)! + m.group(3)!;
      if (_verhoeff(digits)) {
        return '${m.group(1)} ${m.group(2)} ${m.group(3)}';
      }
    }
    if (!allowUnverified) return null;
    final m = _aadhaarRe.firstMatch(text);
    if (m == null) return null;
    return '${m.group(1)} ${m.group(2)} ${m.group(3)}';
  }

  static bool _verhoeff(String num) {
    const d = [
      [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
      [1, 2, 3, 4, 0, 6, 7, 8, 9, 5],
      [2, 3, 4, 0, 1, 7, 8, 9, 5, 6],
      [3, 4, 0, 1, 2, 8, 9, 5, 6, 7],
      [4, 0, 1, 2, 3, 9, 5, 6, 7, 8],
      [5, 9, 8, 7, 6, 0, 4, 3, 2, 1],
      [6, 5, 9, 8, 7, 1, 2, 3, 4, 0],
      [7, 6, 5, 9, 8, 2, 3, 4, 0, 1],
      [8, 7, 6, 5, 9, 3, 4, 0, 1, 2],
      [9, 8, 7, 6, 5, 4, 0, 1, 2, 3],
    ];
    const perm = [
      [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
      [1, 5, 7, 6, 2, 8, 3, 0, 9, 4],
      [5, 8, 0, 3, 7, 9, 6, 1, 4, 2],
      [8, 9, 1, 6, 0, 4, 3, 5, 2, 7],
      [9, 4, 5, 3, 1, 2, 6, 8, 7, 0],
      [4, 2, 8, 6, 5, 7, 3, 9, 0, 1],
      [2, 7, 9, 3, 8, 0, 6, 4, 1, 5],
      [7, 0, 4, 6, 9, 1, 3, 2, 5, 8],
    ];
    final digits = num.split('').map(int.parse).toList().reversed.toList();
    var c = 0;
    for (var i = 0; i < digits.length; i++) {
      c = d[c][perm[i % 8][digits[i]]];
    }
    return c == 0;
  }

  // ── CVV ─────────────────────────────────────────────────────────────────────

  static String? _detectCvv(
    String text,
    List<String> lines, {
    required bool isCard,
    String? cardBrand,
    String? cardNumber,
    String? expiry,
  }) {
    // 1. Explicit label (also handles OCR misreads like CW / CSC / multi-line).
    final labeled = _cvvLabelRe.firstMatch(text);
    if (labeled != null) {
      return labeled.group(1);
    }
    if (!isCard) return null;

    final expectedLen = cardBrand == 'Amex' ? 4 : 3;
    final cardDigits = (cardNumber ?? '').replaceAll(RegExp(r'\D'), '');
    final cardChunks = <String>{
      for (var i = 0; i + 4 <= cardDigits.length; i += 4)
        cardDigits.substring(i, i + 4),
    };

    // 2. Signature-strip / last-4 line heuristic on card backs:
    //    Indian cards typically print "<last4> <CVV>" or a standalone 3-digit
    //    number near "SIGNATURE" / "AUTHORISED" / "NOT VALID".
    final tail = cardDigits.length >= 4
        ? cardDigits.substring(cardDigits.length - 4)
        : null;
    if (tail != null) {
      final afterTailRe = RegExp(
        '(?<!\\d)$tail[\\s\\-\\/]+(\\d{$expectedLen})(?!\\d)',
      );
      final m = afterTailRe.firstMatch(text);
      if (m != null) {
        final cand = m.group(1)!;
        if (!_isBadCvvCandidate(cand, expiry, cardChunks)) return cand;
      }
    }

    // Check lines near signature-panel cues first.
    final sigCueRe = RegExp(
      r'(SIGN|SIGNATURE|AUTHORIS|AUTHORIZ|NOT VALID|SECURITY|CW|CVV|CVC)',
      caseSensitive: false,
    );
    for (var i = 0; i < lines.length; i++) {
      if (!sigCueRe.hasMatch(lines[i])) continue;
      for (var j = i; j < lines.length && j <= i + 2; j++) {
        final line = lines[j];
        if (RegExp(r'(1800|1860|TOLL|HELPLINE|PIN|WWW|HTTP)', caseSensitive: false)
            .hasMatch(line)) {
          continue;
        }
        for (final m in _cvvStandaloneRe.allMatches(line)) {
          final cand = m.group(1)!;
          if (cand.length == expectedLen &&
              !_isBadCvvCandidate(cand, expiry, cardChunks)) {
            return cand;
          }
        }
      }
    }

    // 3. Standalone 3-digit (4-digit Amex) line on card back.
    for (final line in lines) {
      final trimmed = line.trim();
      if (RegExp('^\\d{$expectedLen}\$').hasMatch(trimmed) &&
          !_isBadCvvCandidate(trimmed, expiry, cardChunks)) {
        return trimmed;
      }
    }

    return null;
  }

  static bool _isBadCvvCandidate(
    String cand,
    String? expiry,
    Set<String> cardChunks,
  ) {
    if (cardChunks.contains(cand)) return true;
    final asInt = int.tryParse(cand) ?? -1;
    // Avoid picking calendar years (1990..2045) for 4-digit candidates.
    if (cand.length == 4 && asInt >= 1980 && asInt <= 2050) return true;
    if (expiry != null && expiry.replaceAll(RegExp(r'\D'), '').contains(cand)) {
      return true;
    }
    return false;
  }

  // ── Name ────────────────────────────────────────────────────────────────────

  static String? _detectName(List<String> lines, {required bool isCard}) {
    // 1. Explicit labels
    for (final line in lines) {
      final m = RegExp(
        r'^\s*(?:Name|Full Name|Cardholder|Card Holder|Holder|Account Holder|Customer Name)\s*[:\-]\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line);
      if (m != null) {
        final value = m.group(1)!.trim();
        if (_isPlausibleName(value)) return _cleanName(value);
      }
    }

    // 2. For cards, prioritize lines right after VALID THRU / EXP / MEMBER SINCE.
    if (isCard) {
      for (var i = 0; i < lines.length; i++) {
        final u = lines[i].toUpperCase();
        if (u.contains('VALID') ||
            u.contains('EXP') ||
            u.contains('MEMBER SINCE') ||
            RegExp(r'\b\d{2}\s*[\/\-]\s*\d{2,4}\b').hasMatch(lines[i])) {
          for (var j = i + 1; j < lines.length && j <= i + 2; j++) {
            final t = lines[j].trim();
            if (_isPlausibleName(t) &&
                RegExp(r'^[A-Za-z][A-Za-z\s\.]+$').hasMatch(t)) {
              return _cleanName(t);
            }
          }
        }
      }
    }

    // 3. All-caps name line heuristic (filtered through boilerplate stoplist).
    for (final line in lines) {
      final t = line.trim();
      if (!RegExp(r'^[A-Z][A-Z\s\.]+$').hasMatch(t)) continue;
      if (_isPlausibleName(t)) return _cleanName(t);
    }

    // 4. Title-case name line (e.g. "Rahul Sharma")
    for (final line in lines) {
      final t = line.trim();
      if (!RegExp(r'^[A-Z][a-z]+(?:\s+[A-Z][a-z]+){1,3}$').hasMatch(t)) {
        continue;
      }
      if (_isPlausibleName(t)) return _cleanName(t);
    }
    return null;
  }

  static bool _isPlausibleName(String raw) {
    final t = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (t.length < 4 || t.length > 42) return false;
    // Reject anything with digits (card numbers, Aadhaar, dates, phones).
    if (RegExp(r'\d').hasMatch(t)) return false;
    // Reject punctuation other than dot / hyphen / apostrophe.
    if (RegExp(r"[^A-Za-z\s\.\-\']").hasMatch(t)) return false;
    final words = t
        .split(' ')
        .map((w) => w.replaceAll('.', '').toUpperCase())
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty || words.length > 4) return false;
    // If single word, only allow if length >= 5 and not a stopword.
    if (words.length == 1 && words.first.length < 5) return false;
    // Reject if ANY word is a bank/card/gov boilerplate word or majority are.
    var stopHits = 0;
    for (final w in words) {
      if (_nameStopWords.contains(w)) stopHits++;
    }
    if (stopHits > 0) return false;
    // Reject lines where every word is just 1-2 letters (OCR noise).
    if (words.every((w) => w.length <= 2)) return false;
    return true;
  }

  static String _cleanName(String v) {
    return v
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim()
        .split(' ')
        .map(
          (w) => w.isEmpty
              ? w
              : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}',
        )
        .join(' ');
  }

  // ── Dates ───────────────────────────────────────────────────────────────────

  static String? _detectDate(
    String text,
    List<String> lines,
    List<String> keywords,
  ) {
    for (final line in lines) {
      final upper = line.toUpperCase();
      if (keywords.any(upper.contains)) {
        final m = _dateRe.firstMatch(line);
        if (m != null) return _normDate(m);
      }
    }
    for (final kw in keywords) {
      final idx = text.toUpperCase().indexOf(kw);
      if (idx < 0) continue;
      final slice = text.substring(idx, (idx + 80).clamp(0, text.length));
      final m = _dateRe.firstMatch(slice);
      if (m != null) return _normDate(m);
    }
    return null;
  }

  static String _normDate(RegExpMatch m) {
    final d = m.group(1)!.padLeft(2, '0');
    final mo = m.group(2)!.padLeft(2, '0');
    var y = m.group(3)!;
    if (y.length == 2) y = '20$y';
    return '$d/$mo/$y';
  }

  /// Matches card-style MM/YY expiry dates (no day part).
  static String? _detectShortDate(
    String text,
    List<String> lines,
    List<String> keywords,
  ) {
    for (final line in lines) {
      final upper = line.toUpperCase();
      if (keywords.any(upper.contains)) {
        final m = _shortDateRe.firstMatch(line);
        if (m != null && _validShortDate(m)) return _normShortDate(m);
      }
    }
    for (final kw in keywords) {
      final idx = text.toUpperCase().indexOf(kw);
      if (idx < 0) continue;
      final slice = text.substring(idx, (idx + 60).clamp(0, text.length));
      final m = _shortDateRe.firstMatch(slice);
      if (m != null && _validShortDate(m)) return _normShortDate(m);
    }
    return null;
  }

  static String? _detectStandaloneCardExpiry(List<String> lines) {
    for (final line in lines) {
      // Skip full dd/mm/yyyy dates.
      if (_dateRe.hasMatch(line)) continue;
      for (final m in _shortDateRe.allMatches(line)) {
        if (_validShortDate(m)) return _normShortDate(m);
      }
    }
    return null;
  }

  static bool _validShortDate(RegExpMatch m) {
    final mo = int.tryParse(m.group(1)!) ?? 0;
    if (mo < 1 || mo > 12) return false;
    final yStr = m.group(2)!;
    final y = int.tryParse(yStr) ?? 0;
    if (yStr.length == 2) return y >= 20 && y <= 50;
    if (yStr.length == 4) return y >= 2020 && y <= 2050;
    return false;
  }

  static String _normShortDate(RegExpMatch m) {
    final mo = m.group(1)!.padLeft(2, '0');
    var y = m.group(2)!;
    if (y.length == 4) y = y.substring(2);
    return '$mo/$y';
  }

  // ── Address ─────────────────────────────────────────────────────────────────

  static String? _detectAddress(List<String> lines) {
    int start = -1;
    for (var i = 0; i < lines.length; i++) {
      final u = lines[i].toUpperCase();
      if (u.contains('ADDRESS') ||
          u.contains('RESIDENCE') ||
          u.contains('RESIDENT')) {
        start = i;
        break;
      }
    }
    if (start < 0) return null;
    final block = <String>[];
    for (var i = start + 1; i < lines.length && i <= start + 4; i++) {
      final l = lines[i];
      final u = l.toUpperCase();
      if (u.contains('PIN') || RegExp(r'\d{6}').hasMatch(l)) {
        block.add(l);
      } else if (RegExp(r'\d').hasMatch(l) && l.length > 8) {
        block.add(l);
      } else if (block.isEmpty) {
        block.add(l);
      } else {
        break;
      }
    }
    if (block.isEmpty) {
      final m = RegExp(
        r'Address\s*[:\-]\s*(.+)',
        caseSensitive: false,
      ).firstMatch(lines[start]);
      if (m != null) return m.group(1)!.trim();
      return null;
    }
    return block.join(', ');
  }
}
