/// Status classification for a document's expiration date.
enum ExpiryState { none, valid, expiringSoon, expired }

/// Parsed expiration summary for a stored document or card.
class ExpiryInfo {
  const ExpiryInfo({
    required this.state,
    this.date,
    this.daysLeft,
  });

  final ExpiryState state;
  final DateTime? date;
  final int? daysLeft;

  static const none = ExpiryInfo(state: ExpiryState.none);

  String get badgeLabel {
    switch (state) {
      case ExpiryState.expired:
        return 'EXPIRED';
      case ExpiryState.expiringSoon:
        return daysLeft != null && daysLeft! <= 0
            ? 'EXPIRES TODAY'
            : 'EXP ${daysLeft}D';
      case ExpiryState.valid:
      case ExpiryState.none:
        return '';
    }
  }
}

/// Pure-Dart expiry parser supporting card `MM/YY` and ID `DD/MM/YYYY` formats.
class ExpiryService {
  ExpiryService._();

  static const soonThresholdDays = 60;

  static DateTime? parseExpiry(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final s = raw.trim();

    // Card format: MM/YY or MM/YYYY (valid through last day of month).
    final short = RegExp(r'^(\d{1,2})\s*[\/\-]\s*(\d{2,4})$').firstMatch(s);
    if (short != null) {
      final month = int.tryParse(short.group(1)!);
      var year = int.tryParse(short.group(2)!);
      if (month == null || year == null || month < 1 || month > 12) return null;
      if (year < 100) year += 2000;
      // Day 0 of next month gives last day of `month`.
      return DateTime(year, month + 1, 0, 23, 59, 59);
    }

    // Full date: DD/MM/YYYY or DD-MM-YYYY.
    final full = RegExp(
      r'^(\d{1,2})\s*[\/\-\.]\s*(\d{1,2})\s*[\/\-\.]\s*(\d{2,4})$',
    ).firstMatch(s);
    if (full != null) {
      final day = int.tryParse(full.group(1)!);
      final month = int.tryParse(full.group(2)!);
      var year = int.tryParse(full.group(3)!);
      if (day == null || month == null || year == null) return null;
      if (month < 1 || month > 12 || day < 1 || day > 31) return null;
      if (year < 100) year += 2000;
      return DateTime(year, month, day, 23, 59, 59);
    }

    return null;
  }

  static ExpiryInfo evaluate(Map<String, dynamic> doc, {DateTime? now}) {
    final fields = doc['fields'];
    if (fields is! Map) return ExpiryInfo.none;
    final dt = parseExpiry(fields['expiry']?.toString());
    if (dt == null) return ExpiryInfo.none;

    final ref = now ?? DateTime.now();
    final diff = dt.difference(DateTime(ref.year, ref.month, ref.day)).inDays;
    if (diff < 0) {
      return ExpiryInfo(state: ExpiryState.expired, date: dt, daysLeft: diff);
    }
    if (diff <= soonThresholdDays) {
      return ExpiryInfo(
        state: ExpiryState.expiringSoon,
        date: dt,
        daysLeft: diff,
      );
    }
    return ExpiryInfo(state: ExpiryState.valid, date: dt, daysLeft: diff);
  }

  /// Summarizes all expired and soon-expiring documents in a list.
  static ({int expired, int expiringSoon}) summarize(
    Iterable<Map<String, dynamic>> docs, {
    DateTime? now,
  }) {
    var expired = 0;
    var soon = 0;
    for (final d in docs) {
      final info = evaluate(d, now: now);
      if (info.state == ExpiryState.expired) expired++;
      if (info.state == ExpiryState.expiringSoon) soon++;
    }
    return (expired: expired, expiringSoon: soon);
  }
}
