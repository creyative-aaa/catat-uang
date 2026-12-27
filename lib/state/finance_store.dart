import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/finance_models.dart';
import '../utils/formatters.dart';

enum PeriodFilter { daily, monthly, all }

class CategoryBreakdown {
  const CategoryBreakdown({
    required this.category,
    required this.total,
    required this.percentage,
    required this.count,
  });

  final CategoryOption category;
  final int total;
  final double percentage;
  final int count;
}

class DailyCashflowPoint {
  const DailyCashflowPoint({
    required this.date,
    required this.income,
    required this.expense,
  });

  final DateTime date;
  final int income;
  final int expense;
}

class FinanceStore extends ChangeNotifier {
  static const String _storageKey = 'catatuang_store_v1';

  final List<FinanceTransaction> _transactions = [];
  final List<DebtRecord> _debts = [];
  final List<SavingsGoal> _savingsGoals = [];

  bool _loaded = false;
  int _idSeed = 0;

  bool get isLoaded => _loaded;
  List<FinanceTransaction> get transactions => List.unmodifiable(_transactions);
  List<DebtRecord> get debts => List.unmodifiable(_debts);
  List<SavingsGoal> get savingsGoals => List.unmodifiable(_savingsGoals);

  String _nextId(String prefix) {
    _idSeed += 1;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_idSeed';
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    _transactions.clear();
    _debts.clear();
    _savingsGoals.clear();

    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        final txList = decoded['transactions'] as List<dynamic>? ?? const [];
        final debtList = decoded['debts'] as List<dynamic>? ?? const [];
        final goalList = decoded['savingsGoals'] as List<dynamic>? ?? const [];

        _transactions.addAll(
          txList
              .whereType<Map<String, dynamic>>()
              .map(FinanceTransaction.fromJson),
        );
        _debts.addAll(
          debtList.whereType<Map<String, dynamic>>().map(DebtRecord.fromJson),
        );
        _savingsGoals.addAll(
          goalList.whereType<Map<String, dynamic>>().map(SavingsGoal.fromJson),
        );
        _sortAll();
      } catch (err) {
        debugPrint('CatatUang: gagal memuat data tersimpan: $err');
      }
    }

    _loaded = true;
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode({
      'version': 1,
      'transactions': _transactions.map((t) => t.toJson()).toList(),
      'debts': _debts.map((d) => d.toJson()).toList(),
      'savingsGoals': _savingsGoals.map((g) => g.toJson()).toList(),
    });
    await prefs.setString(_storageKey, payload);
  }

  void _sortAll() {
    _transactions.sort((a, b) => b.date.compareTo(a.date));
    _debts.sort((a, b) {
      if (a.isSettled != b.isSettled) return a.isSettled ? 1 : -1;
      return b.createdAt.compareTo(a.createdAt);
    });
    _savingsGoals.sort((a, b) {
      if (a.isReached != b.isReached) return a.isReached ? 1 : -1;
      return b.createdAt.compareTo(a.createdAt);
    });
  }

  // ---------------------------------------------------------------------------
  // Transactions CRUD
  // ---------------------------------------------------------------------------

  Future<FinanceTransaction> addTransaction({
    required TransactionType type,
    required int amount,
    required String categoryId,
    required DateTime date,
    String note = '',
  }) async {
    final tx = FinanceTransaction(
      id: _nextId('tx'),
      type: type,
      amount: amount,
      categoryId: categoryId,
      date: date,
      note: note.trim(),
    );
    _transactions.add(tx);
    _sortAll();
    notifyListeners();
    await _persist();
    return tx;
  }

  Future<void> updateTransaction(FinanceTransaction updated) async {
    final idx = _transactions.indexWhere((t) => t.id == updated.id);
    if (idx == -1) return;
    _transactions[idx] = updated;
    _sortAll();
    notifyListeners();
    await _persist();
  }

  Future<void> deleteTransaction(String id) async {
    _transactions.removeWhere((t) => t.id == id);
    notifyListeners();
    await _persist();
  }

  // ---------------------------------------------------------------------------
  // Debts & Receivables CRUD + Payments
  // ---------------------------------------------------------------------------

  Future<DebtRecord> addDebt({
    required String personName,
    required DebtType type,
    required int totalAmount,
    DateTime? dueDate,
    String note = '',
  }) async {
    final record = DebtRecord(
      id: _nextId('debt'),
      personName: personName.trim(),
      type: type,
      totalAmount: totalAmount,
      paidAmount: 0,
      createdAt: DateTime.now(),
      dueDate: dueDate,
      note: note.trim(),
    );
    _debts.add(record);
    _sortAll();
    notifyListeners();
    await _persist();
    return record;
  }

  Future<void> updateDebt(DebtRecord updated) async {
    final idx = _debts.indexWhere((d) => d.id == updated.id);
    if (idx == -1) return;
    _debts[idx] = updated;
    _sortAll();
    notifyListeners();
    await _persist();
  }

  Future<void> recordDebtPayment({
    required String debtId,
    required int amount,
    DateTime? date,
    String note = '',
    bool alsoAddTransaction = true,
  }) async {
    final idx = _debts.indexWhere((d) => d.id == debtId);
    if (idx == -1 || amount <= 0) return;
    final current = _debts[idx];
    final effectiveAmount = amount.clamp(0, current.remainingAmount);
    if (effectiveAmount <= 0) return;

    final payDate = date ?? DateTime.now();
    final payment = DebtPayment(
      id: _nextId('dpay'),
      amount: effectiveAmount,
      date: payDate,
      note: note.trim(),
    );

    _debts[idx] = current.copyWith(
      paidAmount: current.paidAmount + effectiveAmount,
      payments: [payment, ...current.payments],
    );

    if (alsoAddTransaction) {
      final isOwe = current.type == DebtType.owe;
      final defaultNote = isOwe
          ? 'Bayar hutang ke ${current.personName}'
          : 'Terima piutang dari ${current.personName}';
      _transactions.add(
        FinanceTransaction(
          id: _nextId('tx'),
          type: isOwe ? TransactionType.expense : TransactionType.income,
          amount: effectiveAmount,
          categoryId: isOwe ? 'bayar_hutang' : 'terima_piutang',
          date: payDate,
          note: note.trim().isNotEmpty ? '$defaultNote (${note.trim()})' : defaultNote,
        ),
      );
    }

    _sortAll();
    notifyListeners();
    await _persist();
  }

  Future<void> deleteDebt(String id) async {
    _debts.removeWhere((d) => d.id == id);
    notifyListeners();
    await _persist();
  }

  // ---------------------------------------------------------------------------
  // Savings Goals CRUD + Deposit / Withdraw
  // ---------------------------------------------------------------------------

  Future<SavingsGoal> addSavingsGoal({
    required String name,
    required int targetAmount,
    int initialSaved = 0,
    String iconId = 'umum',
    DateTime? targetDate,
    String note = '',
  }) async {
    final now = DateTime.now();
    final entries = initialSaved > 0
        ? [
            SavingsEntry(
              id: _nextId('sav'),
              amount: initialSaved,
              isDeposit: true,
              date: now,
              note: 'Saldo awal',
            ),
          ]
        : <SavingsEntry>[];

    final goal = SavingsGoal(
      id: _nextId('goal'),
      name: name.trim(),
      targetAmount: targetAmount,
      savedAmount: initialSaved,
      iconId: iconId,
      createdAt: now,
      targetDate: targetDate,
      note: note.trim(),
      entries: entries,
    );
    _savingsGoals.add(goal);
    _sortAll();
    notifyListeners();
    await _persist();
    return goal;
  }

  Future<void> updateSavingsGoal(SavingsGoal updated) async {
    final idx = _savingsGoals.indexWhere((g) => g.id == updated.id);
    if (idx == -1) return;
    _savingsGoals[idx] = updated;
    _sortAll();
    notifyListeners();
    await _persist();
  }

  Future<void> adjustSavings({
    required String goalId,
    required int amount,
    required bool isDeposit,
    DateTime? date,
    String note = '',
    bool alsoAddTransaction = true,
  }) async {
    final idx = _savingsGoals.indexWhere((g) => g.id == goalId);
    if (idx == -1 || amount <= 0) return;

    final current = _savingsGoals[idx];
    final effectiveAmount =
        isDeposit ? amount : amount.clamp(0, current.savedAmount);
    if (effectiveAmount <= 0) return;

    final entryDate = date ?? DateTime.now();
    final entry = SavingsEntry(
      id: _nextId('sav'),
      amount: effectiveAmount,
      isDeposit: isDeposit,
      date: entryDate,
      note: note.trim(),
    );

    _savingsGoals[idx] = current.copyWith(
      savedAmount: isDeposit
          ? current.savedAmount + effectiveAmount
          : current.savedAmount - effectiveAmount,
      entries: [entry, ...current.entries],
    );

    if (alsoAddTransaction) {
      final baseNote = isDeposit
          ? 'Setor tabungan: ${current.name}'
          : 'Tarik tabungan: ${current.name}';
      _transactions.add(
        FinanceTransaction(
          id: _nextId('tx'),
          type: isDeposit ? TransactionType.expense : TransactionType.income,
          amount: effectiveAmount,
          categoryId: isDeposit ? 'tabungan_keluar' : 'tarik_tabungan',
          date: entryDate,
          note: note.trim().isNotEmpty ? '$baseNote (${note.trim()})' : baseNote,
        ),
      );
    }

    _sortAll();
    notifyListeners();
    await _persist();
  }

  Future<void> deleteSavingsGoal(String id) async {
    _savingsGoals.removeWhere((g) => g.id == id);
    notifyListeners();
    await _persist();
  }

  // ---------------------------------------------------------------------------
  // Summaries & Analytics
  // ---------------------------------------------------------------------------

  int get totalBalance {
    int balance = 0;
    for (final tx in _transactions) {
      balance += tx.type == TransactionType.income ? tx.amount : -tx.amount;
    }
    return balance;
  }

  int get totalRemainingOwe => _debts
      .where((d) => d.type == DebtType.owe && !d.isSettled)
      .fold(0, (sum, d) => sum + d.remainingAmount);

  int get totalRemainingOwedToMe => _debts
      .where((d) => d.type == DebtType.owedToMe && !d.isSettled)
      .fold(0, (sum, d) => sum + d.remainingAmount);

  int get totalSavings =>
      _savingsGoals.fold(0, (sum, g) => sum + g.savedAmount);

  List<FinanceTransaction> filteredTransactions({
    required PeriodFilter period,
    required DateTime anchorDate,
    TransactionType? typeFilter,
  }) {
    return _transactions.where((tx) {
      if (typeFilter != null && tx.type != typeFilter) return false;
      switch (period) {
        case PeriodFilter.daily:
          return IdFormatters.isSameDay(tx.date, anchorDate);
        case PeriodFilter.monthly:
          return IdFormatters.isSameMonth(tx.date, anchorDate);
        case PeriodFilter.all:
          return true;
      }
    }).toList();
  }

  int sumByType(List<FinanceTransaction> list, TransactionType type) {
    return list
        .where((tx) => tx.type == type)
        .fold(0, (sum, tx) => sum + tx.amount);
  }

  List<CategoryBreakdown> expenseBreakdown(List<FinanceTransaction> list) {
    final expenses = list.where((tx) => tx.type == TransactionType.expense);
    final totals = <String, int>{};
    final counts = <String, int>{};
    int grandTotal = 0;

    for (final tx in expenses) {
      totals[tx.categoryId] = (totals[tx.categoryId] ?? 0) + tx.amount;
      counts[tx.categoryId] = (counts[tx.categoryId] ?? 0) + 1;
      grandTotal += tx.amount;
    }

    if (grandTotal == 0) return const [];

    final result = totals.entries.map((entry) {
      final cat = FinanceCategories.findById(entry.key, TransactionType.expense);
      return CategoryBreakdown(
        category: cat,
        total: entry.value,
        percentage: (entry.value / grandTotal) * 100,
        count: counts[entry.key] ?? 0,
      );
    }).toList();

    result.sort((a, b) => b.total.compareTo(a.total));
    return result;
  }

  List<DailyCashflowPoint> last7DaysCashflow({DateTime? referenceDate}) {
    final ref = referenceDate ?? DateTime.now();
    final today = DateTime(ref.year, ref.month, ref.day);
    final points = <DailyCashflowPoint>[];

    for (int offset = 6; offset >= 0; offset--) {
      final day = today.subtract(Duration(days: offset));
      int income = 0;
      int expense = 0;
      for (final tx in _transactions) {
        if (IdFormatters.isSameDay(tx.date, day)) {
          if (tx.type == TransactionType.income) {
            income += tx.amount;
          } else {
            expense += tx.amount;
          }
        }
      }
      points.add(DailyCashflowPoint(date: day, income: income, expense: expense));
    }
    return points;
  }

  // ---------------------------------------------------------------------------
  // Optional Sample Data & Clear
  // ---------------------------------------------------------------------------

  Future<void> loadSampleData() async {
    final now = DateTime.now();
    _transactions
      ..clear()
      ..addAll([
        FinanceTransaction(
          id: _nextId('tx'),
          type: TransactionType.income,
          amount: 5500000,
          categoryId: 'gaji',
          date: now.subtract(const Duration(days: 3)),
          note: 'Gaji bulanan',
        ),
        FinanceTransaction(
          id: _nextId('tx'),
          type: TransactionType.expense,
          amount: 45000,
          categoryId: 'makan',
          date: now,
          note: 'Makan siang & kopi',
        ),
        FinanceTransaction(
          id: _nextId('tx'),
          type: TransactionType.expense,
          amount: 30000,
          categoryId: 'transport',
          date: now,
          note: 'Bensin motor',
        ),
        FinanceTransaction(
          id: _nextId('tx'),
          type: TransactionType.expense,
          amount: 215000,
          categoryId: 'belanja',
          date: now.subtract(const Duration(days: 1)),
          note: 'Kebutuhan bulanan',
        ),
        FinanceTransaction(
          id: _nextId('tx'),
          type: TransactionType.expense,
          amount: 150000,
          categoryId: 'tagihan',
          date: now.subtract(const Duration(days: 2)),
          note: 'Paket data & listrik',
        ),
        FinanceTransaction(
          id: _nextId('tx'),
          type: TransactionType.income,
          amount: 650000,
          categoryId: 'usaha',
          date: now.subtract(const Duration(days: 1)),
          note: 'Proyek desain freelance',
        ),
      ]);

    _debts
      ..clear()
      ..addAll([
        DebtRecord(
          id: _nextId('debt'),
          personName: 'Raka',
          type: DebtType.owe,
          totalAmount: 500000,
          paidAmount: 200000,
          createdAt: now.subtract(const Duration(days: 5)),
          dueDate: now.add(const Duration(days: 10)),
          note: 'Patungan tiket perjalanan',
          payments: [
            DebtPayment(
              id: _nextId('dpay'),
              amount: 200000,
              date: now.subtract(const Duration(days: 2)),
              note: 'Cicilan pertama',
            ),
          ],
        ),
        DebtRecord(
          id: _nextId('debt'),
          personName: 'Dina',
          type: DebtType.owedToMe,
          totalAmount: 300000,
          paidAmount: 0,
          createdAt: now.subtract(const Duration(days: 2)),
          dueDate: now.add(const Duration(days: 7)),
          note: 'Talangan makan bareng',
        ),
      ]);

    _savingsGoals
      ..clear()
      ..addAll([
        SavingsGoal(
          id: _nextId('goal'),
          name: 'Dana Darurat',
          targetAmount: 10000000,
          savedAmount: 3500000,
          iconId: 'darurat',
          createdAt: now.subtract(const Duration(days: 14)),
          targetDate: now.add(const Duration(days: 180)),
          note: 'Target 3x pengeluaran bulanan',
        ),
        SavingsGoal(
          id: _nextId('goal'),
          name: 'Upgrade HP Baru',
          targetAmount: 8000000,
          savedAmount: 2250000,
          iconId: 'gadget',
          createdAt: now.subtract(const Duration(days: 7)),
          targetDate: now.add(const Duration(days: 120)),
          note: 'Nabung rutin tiap gajian',
        ),
      ]);

    _sortAll();
    notifyListeners();
    await _persist();
  }

  Future<void> clearAllData() async {
    _transactions.clear();
    _debts.clear();
    _savingsGoals.clear();
    notifyListeners();
    await _persist();
  }
}
