import 'expense.dart';
import 'trip.dart';

/// Spent vs budget for one trip.
class TripBudgetSummary {
  final double budget;
  final double spent;

  /// Expenses in another currency, which are left out of [spent].
  final int otherCurrencyCount;

  const TripBudgetSummary({
    required this.budget,
    required this.spent,
    required this.otherCurrencyCount,
  });

  factory TripBudgetSummary.from(Trip trip, Iterable<Expense> expenses) {
    final base = trip.baseCurrency.trim().toUpperCase();
    var spent = 0.0;
    var other = 0;
    for (final e in expenses) {
      if (e.currency.trim().toUpperCase() == base) {
        spent += e.amount;
      } else {
        other++;
      }
    }
    return TripBudgetSummary(
      budget: trip.effectiveBudget,
      spent: spent,
      otherCurrencyCount: other,
    );
  }

  bool get hasBudget => budget > 0;
  double get remaining => budget - spent;
  bool get isOverBudget => hasBudget && spent > budget;
  double get usedFraction => hasBudget ? spent / budget : 0;
}
