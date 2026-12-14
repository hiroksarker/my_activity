import 'package:flutter_test/flutter_test.dart';
import 'package:my_activity/core/initialization/app_initializer.dart';
import 'package:my_activity/features/finances/models/transaction_enums.dart';
import 'package:my_activity/features/finances/providers/transaction_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  sqfliteFfiInit();

  late Database db;

  setUp(() async {
    db = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        version: AppInitializer.databaseVersion,
        onCreate: (db, _) => AppInitializer.createTables(db),
      ),
    );
  });

  tearDown(() => db.close());

  Future<int> count() async =>
      (await db.rawQuery('SELECT COUNT(*) AS n FROM transactions')).first['n']
          as int;

  test('new recurring transactions get a first due date', () async {
    final provider = TransactionProvider(db);
    await provider.initialized;
    await provider.createTransaction(
      title: 'Rent',
      amount: 500,
      type: TransactionType.expense,
      category: 'Housing',
      isRecurring: true,
      recurrenceType: 'monthly',
    );
    final row = (await db.query('transactions')).single;
    expect(row['nextOccurrence'], isNotNull);
    expect(row['isRecurring'], 1);
  });

  test('due transactions catch up once and never duplicate', () async {
    final provider = TransactionProvider(db);
    await provider.initialized;

    final start = DateTime(2026, 3, 1, 9);
    await db.insert('transactions', {
      'id': 'seed',
      'title': 'Coffee',
      'amount': 3.5,
      'category': 'Food',
      'createdAt': start.subtract(const Duration(days: 1)).toIso8601String(),
      'updatedAt': start.toIso8601String(),
      'type': 'expense',
      'isRecurring': 1,
      'recurrenceType': 'daily',
      'nextOccurrence': start.toIso8601String(),
    });

    final now = DateTime(2026, 3, 3, 12);
    await provider.processRecurringTransactions(now: now);

    // Mar 1, Mar 2 and Mar 3 were due: three copies plus the original.
    expect(await count(), 4);

    // Running again at the same time must not add anything.
    await provider.processRecurringTransactions(now: now);
    expect(await count(), 4);

    final pending =
        await db.query('transactions', where: 'nextOccurrence IS NOT NULL');
    expect(pending, hasLength(1));
    expect(DateTime.parse(pending.single['nextOccurrence'] as String),
        DateTime(2026, 3, 4, 9));
  });
}
