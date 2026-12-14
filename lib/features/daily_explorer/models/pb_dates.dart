/// Date helpers for PocketBase records.
///
/// PocketBase stores dates in UTC as `2024-01-31 18:00:00.000Z` and returns an
/// empty string for an empty date field. `DateTime.parse('')` throws, and a
/// UTC date shown with `DateFormat` prints the wrong local time, so every
/// date read from or written to PocketBase goes through these helpers.
library;

/// Parses a PocketBase date, returning local time, or `null` when empty.
DateTime? parsePbDate(dynamic value) {
  if (value == null) return null;
  if (value is DateTime) return value.toLocal();
  if (value is! String || value.trim().isEmpty) return null;
  return DateTime.tryParse(value.trim())?.toLocal();
}

/// Like [parsePbDate] but never null.
DateTime parsePbDateOr(dynamic value, DateTime fallback) =>
    parsePbDate(value) ?? fallback;

/// Formats a date the way PocketBase stores it, so string comparisons in
/// filters (`startTime < "..."`) work.
String toPbDate(DateTime value) {
  final iso = value.toUtc().toIso8601String(); // 2024-01-31T18:00:00.000Z
  return iso.replaceFirst('T', ' ');
}
