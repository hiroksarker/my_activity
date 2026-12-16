import 'package:flutter/material.dart';
import 'package:sqflite_sqlcipher/sqflite.dart';
import 'package:logger/logger.dart';
import 'package:uuid/uuid.dart';
import '../models/financial_transaction.dart' as models;
import '../models/transaction_history.dart';
import '../models/transaction_enums.dart';

class TransactionProvider extends ChangeNotifier {
  final _logger = Logger();
  final Database _database;
  final _uuid = const Uuid();
  List<models.FinancialTransaction> _transactions = [];
  List<TransactionHistory> _history = [];
  bool _isLoading = false;
  String? _error;
  bool _hasInitialized = false;

  TransactionProvider(this._database) {
    initialized = _init();
  }

  /// Completes once the first load from the database has finished.
  late final Future<void> initialized;

  bool get hasInitialized => _hasInitialized;
  List<models.FinancialTransaction> get transactions => _transactions;
  List<TransactionHistory> get history => _history;
  bool get isLoading => _isLoading;
  String? get error => _error;

  // Financial getters
  List<models.FinancialTransaction> get expenses => _transactions.where((t) => t.type == TransactionType.expense).toList();
  List<models.FinancialTransaction> get income => _transactions.where((t) => t.type == TransactionType.income).toList();

  Future<void> _init() async {
    await _loadTransactions();
    await _loadHistory();
    // Create any recurring transactions that came due while the app was closed.
    try {
      await processRecurringTransactions();
    } catch (e) {
      _logger.e('Error processing recurring transactions', error: e);
    }
    _hasInitialized = true;
    notifyListeners();
  }

  Future<void> _loadTransactions() async {
    try {
      _isLoading = true;
      notifyListeners();

      final List<Map<String, dynamic>> transactions = await _database.query(
        'transactions',
        orderBy: 'createdAt DESC',
      );

      _transactions = transactions.map((map) => models.FinancialTransaction.fromMap(map)).toList();
      _error = null;
    } catch (e) {
      _logger.e('Error loading transactions', error: e);
      _error = 'Failed to load transactions';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadHistory() async {
    try {
      final List<Map<String, dynamic>> history = await _database.query(
        'transaction_history',
        orderBy: 'timestamp DESC',
      );

      _history = history.map((map) => TransactionHistory.fromMap(map)).toList();
      notifyListeners();
    } catch (e) {
      _logger.e('Error loading transaction history', error: e);
    }
  }

  Future<void> createTransaction({
    required String title,
    String? description,
    required double amount,
    required TransactionType type,
    required String category,
    String? subcategory,
    bool isRecurring = false,
    String? recurrenceType,
    String? categoryIcon,
    String? categoryColor,
  }) async {
    try {
      final now = DateTime.now();
      // Without a first nextOccurrence a recurring transaction never repeats.
      final firstNext = isRecurring && recurrenceType != null
          ? calculateNextOccurrence(now, recurrenceType)
          : null;
      final transaction = models.FinancialTransaction(
        id: _uuid.v4(),
        title: title,
        description: description,
        amount: amount,
        type: type,
        category: category,
        subcategory: subcategory,
        createdAt: now,
        updatedAt: now,
        isRecurring: isRecurring && firstNext != null,
        recurrenceType: firstNext != null ? recurrenceType : null,
        nextOccurrence: firstNext,
        categoryIcon: categoryIcon,
        categoryColor: categoryColor,
      );

      await _database.insert('transactions', transaction.toMap());
      await _addToHistory(transaction, 'created');
      await _loadTransactions();
    } catch (e) {
      _logger.e('Error creating transaction', error: e);
      rethrow;
    }
  }

  Future<void> updateTransaction(models.FinancialTransaction transaction) async {
    try {
      await _database.update(
        'transactions',
        transaction.toMap(),
        where: 'id = ?',
        whereArgs: [transaction.id],
      );
      await _addToHistory(transaction, 'updated');
      await _loadTransactions();
    } catch (e) {
      _logger.e('Error updating transaction', error: e);
      rethrow;
    }
  }

  Future<void> deleteTransaction(String id) async {
    try {
      final transaction = _transactions.firstWhere((t) => t.id == id);
      await _database.delete(
        'transactions',
        where: 'id = ?',
        whereArgs: [id],
      );
      await _addToHistory(transaction, 'deleted');
      await _loadTransactions();
    } catch (e) {
      _logger.e('Error deleting transaction', error: e);
      rethrow;
    }
  }

  Future<void> _addToHistory(models.FinancialTransaction transaction, String action) async {
    try {
      final history = TransactionHistory(
        id: _uuid.v4(),
        transactionId: transaction.id,
        action: action,
        description: 'Transaction ${action.toLowerCase()}',
        timestamp: DateTime.now(),
      );

      await _database.insert('transaction_history', history.toMap());
      await _loadHistory();
    } catch (e) {
      _logger.e('Error adding to transaction history', error: e);
    }
  }

  Future<List<models.FinancialTransaction>> getTransactionsByDateRange(DateTime start, DateTime end) async {
    try {
      final List<Map<String, dynamic>> transactions = await _database.query(
        'transactions',
        where: 'createdAt >= ? AND createdAt < ?',
        // Include the whole end day. Comparing with the end date at 00:00
        // (what the date range picker returns) dropped that day's entries.
        whereArgs: [
          DateTime(start.year, start.month, start.day).toIso8601String(),
          DateTime(end.year, end.month, end.day + 1).toIso8601String(),
        ],
        orderBy: 'createdAt DESC',
      );

      return transactions.map((map) => models.FinancialTransaction.fromMap(map)).toList();
    } catch (e) {
      _logger.e('Error getting transactions by date range', error: e);
      rethrow;
    }
  }

  Future<List<models.FinancialTransaction>> getTransactionsByCategory(String category) async {
    try {
      final List<Map<String, dynamic>> transactions = await _database.query(
        'transactions',
        where: 'category = ?',
        whereArgs: [category],
        orderBy: 'createdAt DESC',
      );

      return transactions.map((map) => models.FinancialTransaction.fromMap(map)).toList();
    } catch (e) {
      _logger.e('Error getting transactions by category', error: e);
      rethrow;
    }
  }

  /// Creates the copies of recurring transactions that are due.
  ///
  /// Each due row hands its schedule over to the new copy (its own
  /// `nextOccurrence` is cleared), so running this twice never creates
  /// duplicates. Missed periods are caught up one by one.
  Future<void> processRecurringTransactions({DateTime? now}) async {
    final current = now ?? DateTime.now();
    final due = await _database.query(
      'transactions',
      where: 'isRecurring = 1 AND nextOccurrence IS NOT NULL AND nextOccurrence <= ?',
      whereArgs: [current.toIso8601String()],
    );
    if (due.isEmpty) return;

    for (final row in due) {
      var source = models.FinancialTransaction.fromMap(row);
      final recurrenceType = source.recurrenceType;
      if (recurrenceType == null) continue;

      // Safety cap so a corrupt date can never loop forever.
      for (var i = 0; i < 400; i++) {
        final occurrence = source.nextOccurrence;
        if (occurrence == null || occurrence.isAfter(current)) break;

        final following = calculateNextOccurrence(occurrence, recurrenceType);
        final copy = source.copyWith(
          id: _uuid.v4(),
          createdAt: occurrence,
          updatedAt: current,
          nextOccurrence: following,
        );

        await _database.transaction((txn) async {
          await txn.insert('transactions', copy.toMap());
          await txn.update(
            'transactions',
            {'nextOccurrence': null, 'updatedAt': current.toIso8601String()},
            where: 'id = ?',
            whereArgs: [source.id],
          );
        });
        await _addToHistory(copy, 'recurred');
        if (following == null) break;
        source = copy;
      }
    }

    await _loadTransactions();
  }

  /// Next date for a recurrence. Month ends are clamped, so Jan 31 monthly
  /// becomes Feb 28/29 instead of rolling over into March.
  static DateTime? calculateNextOccurrence(DateTime current, String recurrenceType) {
    DateTime clamp(int year, int month, int day) {
      final lastDay = DateTime(year, month + 1, 0).day;
      return DateTime(year, month, day > lastDay ? lastDay : day,
          current.hour, current.minute, current.second);
    }

    switch (recurrenceType.toLowerCase()) {
      case 'daily':
        return DateTime(current.year, current.month, current.day + 1,
            current.hour, current.minute, current.second);
      case 'weekly':
        return DateTime(current.year, current.month, current.day + 7,
            current.hour, current.minute, current.second);
      case 'monthly':
        final month = current.month == 12 ? 1 : current.month + 1;
        final year = current.month == 12 ? current.year + 1 : current.year;
        return clamp(year, month, current.day);
      case 'yearly':
        return clamp(current.year + 1, current.month, current.day);
      default:
        return null;
    }
  }

  // Financial calculation methods
  Future<double> getNetIncome(DateTime start, DateTime end) async {
    try {
      final transactions = await getTransactionsByDateRange(start, end);
      double total = 0;
      for (final transaction in transactions) {
        // Older versions saved expenses as negative numbers, which made
        // expenses *increase* net income. Use the size of the amount.
        if (transaction.type == TransactionType.income) {
          total += transaction.amount.abs();
        } else {
          total -= transaction.amount.abs();
        }
      }
      return total;
    } catch (e) {
      _logger.e('Error calculating net income', error: e);
      rethrow;
    }
  }

  Future<Map<String, double>> getIncomeBySource(DateTime start, DateTime end) async {
    try {
      final transactions = await getTransactionsByDateRange(start, end);
      final Map<String, double> incomeBySource = {};
      
      for (final transaction in transactions) {
        if (transaction.type == TransactionType.income) {
          incomeBySource[transaction.category] = (incomeBySource[transaction.category] ?? 0) + transaction.amount.abs();
        }
      }
      
      return incomeBySource;
    } catch (e) {
      _logger.e('Error calculating income by source', error: e);
      rethrow;
    }
  }

  Future<Map<String, double>> getExpensesByCategory(DateTime start, DateTime end) async {
    try {
      final transactions = await getTransactionsByDateRange(start, end);
      final Map<String, double> expensesByCategory = {};
      
      for (final transaction in transactions) {
        if (transaction.type == TransactionType.expense) {
          expensesByCategory[transaction.category] = (expensesByCategory[transaction.category] ?? 0) + transaction.amount.abs();
        }
      }
      
      return expensesByCategory;
    } catch (e) {
      _logger.e('Error calculating expenses by category', error: e);
      rethrow;
    }
  }
} 