import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/core/initialization/app_initializer.dart';
import 'package:my_activity/features/finances/models/transaction_enums.dart';
import 'package:my_activity/features/finances/providers/transaction_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  test('expenses lower net income, including old negative amounts', () async {
    final db = await databaseFactoryFfi.openDatabase(inMemoryDatabasePath,
        options: OpenDatabaseOptions(
          version: AppInitializer.databaseVersion,
          onCreate: (db, _) => AppInitializer.createTables(db),
        ));
    final provider = TransactionProvider(db);
    await provider.initialized;

    await provider.createTransaction(
        title: 'Salary', amount: 1000, type: TransactionType.income, category: 'Salary');
    await provider.createTransaction(
        title: 'Food', amount: 200, type: TransactionType.expense, category: 'Food');
    // A row saved by the old dialog, which stored expenses as negative.
    final now = DateTime.now().toIso8601String();
    await db.insert('transactions', {
      'id': 'legacy',
      'title': 'Taxi',
      'amount': -50.0,
      'category': 'Transport',
      'createdAt': now,
      'updatedAt': now,
      'type': 'expense',
      'isRecurring': 0,
    });

    // The range ends today at midnight, as the date range picker returns it.
    final today = DateTime.now();
    final start = DateTime(today.year, today.month, today.day);
    expect(await provider.getNetIncome(start, start), 750);
    final byCategory = await provider.getExpensesByCategory(start, start);
    expect(byCategory['Food'], 200);
    expect(byCategory['Transport'], 50);

    await db.close();
  });
}
