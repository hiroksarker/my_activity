import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/features/finances/providers/transaction_provider.dart';

void main() {
  DateTime? next(DateTime d, String type) =>
      TransactionProvider.calculateNextOccurrence(d, type);

  test('daily and weekly add days', () {
    expect(next(DateTime(2026, 3, 1, 8), 'daily'), DateTime(2026, 3, 2, 8));
    expect(next(DateTime(2026, 12, 29), 'weekly'), DateTime(2027, 1, 5));
  });

  test('monthly clamps to the end of shorter months', () {
    expect(next(DateTime(2026, 1, 31), 'monthly'), DateTime(2026, 2, 28));
    expect(next(DateTime(2028, 1, 31), 'monthly'), DateTime(2028, 2, 29));
    expect(next(DateTime(2026, 12, 15), 'Monthly'), DateTime(2027, 1, 15));
  });

  test('yearly handles 29 February', () {
    expect(next(DateTime(2028, 2, 29), 'yearly'), DateTime(2029, 2, 28));
  });

  test('unknown recurrence returns null', () {
    expect(next(DateTime(2026, 1, 1), 'hourly'), isNull);
  });
}
