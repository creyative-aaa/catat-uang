import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/finance_models.dart';
import '../services/firebase_sync_service.dart';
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
  FinanceStore({FirebaseSyncService? syncService})
      : _syncService = syncService ?? FirebaseSyncService();

  static const String _storageKey = 'catatuang_store_v1';
  static const String _cloudPrefsKey = 'catatuang_cloud_v1';

  final FirebaseSyncService _syncService;
  final List<FinanceTransaction> _transactions = [];
  final List<DebtRecord> _debts = [];
  final List<SavingsGoal> _savingsGoals = [];

  CloudUserSession? _cloudUser;
  String _familyRole = FamilyRoles.suami;
  List<FamilyBook> _familyBooks = [];
  String? _activeBookId;
  bool _isSyncing = false;
  String? _syncError;
  DateTime? _lastSyncedAt;
  Timer? _pollTimer;

  bool _loaded = false;
  int _idSeed = 0;

  bool get isLoaded => _loaded;
  List<FinanceTransaction> get transactions => List.unmodifiable(_transactions);
  List<DebtRecord> get debts => List.unmodifiable(_debts);
  List<SavingsGoal> get savingsGoals => List.unmodifiable(_savingsGoals);

  CloudUserSession? get cloudUser => _cloudUser;
  bool get isSignedIn => _cloudUser != null;
  String get familyRole => _familyRole;
  List<FamilyBook> get familyBooks => List.unmodifiable(_familyBooks);
  String? get activeBookId => _activeBookId;
  bool get isSyncing => _isSyncing;
  String? get syncError => _syncError;
  DateTime? get lastSyncedAt => _lastSyncedAt;

  FamilyBook? get activeBook {
    if (_activeBookId == null) return null;
    for (final b in _familyBooks) {
      if (b.id == _activeBookId) return b;
    }
    return null;
  }

  bool get isUsingSharedCloudBook => isSignedIn && activeBook != null;

  List<FamilyBook> get memberBooks {
    final uid = _cloudUser?.uid;
    if (uid == null) return const [];
    return _familyBooks.where((b) => b.isMember(uid)).toList();
  }

  List<FamilyBook> get pendingInviteBooks {
    final uid = _cloudUser?.uid;
    final email = _cloudUser?.email.toLowerCase();
    if (uid == null || email == null || email.isEmpty) return const [];
    return _familyBooks
        .where(
          (b) =>
              !b.isMember(uid) &&
              b.invitedEmails.any((e) => e.toLowerCase() == email),
        )
        .toList();
  }

  String _nextId(String prefix) {
    _idSeed += 1;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_idSeed';
  }

  String get _currentAuthorUid => _cloudUser?.uid ?? '';
  String get _currentAuthorName =>
      (_cloudUser?.displayName.isNotEmpty == true) ? _cloudUser!.displayName : _familyRole;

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

    final cloudRaw = prefs.getString(_cloudPrefsKey);
    if (cloudRaw != null && cloudRaw.isNotEmpty) {
      try {
        final cd = jsonDecode(cloudRaw) as Map<String, dynamic>;
        _familyRole = cd['familyRole'] as String? ?? FamilyRoles.suami;
        _activeBookId = cd['activeBookId'] as String?;
        if (cd['cloudUser'] is Map<String, dynamic>) {
          _cloudUser = CloudUserSession.fromJson(
            cd['cloudUser'] as Map<String, dynamic>,
          );
        }
        final rawBooks = cd['familyBooks'] as List<dynamic>? ?? const [];
        _familyBooks = rawBooks
            .whereType<Map<String, dynamic>>()
            .map(FamilyBook.fromJson)
            .toList();
      } catch (err) {
        debugPrint('CatatUang: gagal memuat konfigurasi cloud: $err');
      }
    }

    _loaded = true;
    notifyListeners();

    if (isUsingSharedCloudBook) {
      _startAutoPoll();
      unawaited(syncNow());
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  void _startAutoPoll() {
    _pollTimer?.cancel();
    if (!isUsingSharedCloudBook) return;
    _pollTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      if (isUsingSharedCloudBook && !_isSyncing) {
        unawaited(syncNow(silent: true));
      }
    });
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

  Future<void> _persistCloudPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode({
      'familyRole': _familyRole,
      'activeBookId': _activeBookId,
      'cloudUser': _cloudUser?.toJson(),
      'familyBooks': _familyBooks.map((b) => b.toJson()).toList(),
    });
    await prefs.setString(_cloudPrefsKey, payload);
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
  // Cloud Auth & Family Book Management (Suami–Istri)
  // ---------------------------------------------------------------------------

  Future<void> setFamilyRole(String role) async {
    if (!FamilyRoles.all.contains(role)) return;
    _familyRole = role;
    notifyListeners();
    await _persistCloudPrefs();

    if (_cloudUser != null) {
      try {
        final fresh = await _ensureFreshSession();
        await _syncService.upsertUserProfile(
          session: fresh,
          familyRole: _familyRole,
          activeBookId: _activeBookId ?? '',
        );
      } catch (err) {
        debugPrint('CatatUang: gagal update peran cloud: $err');
      }
    }
  }

  Future<bool> signInWithGoogle() async {
    _isSyncing = true;
    _syncError = null;
    notifyListeners();
    try {
      final session = await _syncService.signInWithGoogleIos();
      if (session == null) {
        _isSyncing = false;
        notifyListeners();
        return false;
      }
      _cloudUser = session;
      await _syncService.upsertUserProfile(
        session: session,
        familyRole: _familyRole,
        activeBookId: _activeBookId ?? '',
      );
      await _refreshBooksInternal(session);
      if (_activeBookId == null && memberBooks.isNotEmpty) {
        _activeBookId = memberBooks.first.id;
      }
      await _persistCloudPrefs();
      if (isUsingSharedCloudBook) {
        await _pullActiveBookData(session);
        _startAutoPoll();
      }
      _isSyncing = false;
      notifyListeners();
      return true;
    } catch (err) {
      _isSyncing = false;
      _syncError = err.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<void> signOutCloud() async {
    _pollTimer?.cancel();
    _cloudUser = null;
    _familyBooks = [];
    _activeBookId = null;
    _syncError = null;
    notifyListeners();
    await _persistCloudPrefs();
  }

  Future<CloudUserSession> _ensureFreshSession() async {
    final current = _cloudUser!;
    final fresh = await _syncService.ensureFreshToken(current);
    if (fresh.idToken != current.idToken) {
      _cloudUser = fresh;
      await _persistCloudPrefs();
    }
    return fresh;
  }

  Future<void> _refreshBooksInternal(CloudUserSession session) async {
    _familyBooks = await _syncService.fetchBooksForUser(session);
    if (_activeBookId != null &&
        !_familyBooks.any((b) => b.id == _activeBookId && b.isMember(session.uid))) {
      _activeBookId = null;
    }
  }

  Future<void> refreshFamilyBooks() async {
    if (_cloudUser == null) return;
    _isSyncing = true;
    _syncError = null;
    notifyListeners();
    try {
      final fresh = await _ensureFreshSession();
      await _refreshBooksInternal(fresh);
      await _persistCloudPrefs();
      _isSyncing = false;
      notifyListeners();
    } catch (err) {
      _isSyncing = false;
      _syncError = err.toString().replaceFirst('Exception: ', '');
      notifyListeners();
    }
  }

  Future<FamilyBook?> createFamilyBook({
    required String name,
    String? inviteSpouseEmail,
    bool uploadExistingLocalData = true,
  }) async {
    if (_cloudUser == null) return null;
    _isSyncing = true;
    _syncError = null;
    notifyListeners();
    try {
      final fresh = await _ensureFreshSession();
      final created = await _syncService.createFamilyBook(
        session: fresh,
        name: name,
        inviteSpouseEmail: inviteSpouseEmail,
      );
      _familyBooks = [created, ..._familyBooks];
      _activeBookId = created.id;
      await _syncService.upsertUserProfile(
        session: fresh,
        familyRole: _familyRole,
        activeBookId: created.id,
      );

      if (uploadExistingLocalData) {
        for (final tx in _transactions) {
          final tagged = tx.copyWith(
            addedByUid: fresh.uid,
            addedByName: fresh.displayName,
            addedByRole: _familyRole,
          );
          await _syncService.upsertTransaction(
            session: fresh,
            bookId: created.id,
            tx: tagged,
          );
        }
        for (final d in _debts) {
          final tagged = d.copyWith(
            addedByUid: fresh.uid,
            addedByName: fresh.displayName,
            addedByRole: _familyRole,
          );
          await _syncService.upsertDebt(
            session: fresh,
            bookId: created.id,
            debt: tagged,
          );
        }
        for (final g in _savingsGoals) {
          final tagged = g.copyWith(
            addedByUid: fresh.uid,
            addedByName: fresh.displayName,
            addedByRole: _familyRole,
          );
          await _syncService.upsertSavingsGoal(
            session: fresh,
            bookId: created.id,
            goal: tagged,
          );
        }
      }

      await _pullActiveBookData(fresh);
      await _persistCloudPrefs();
      _startAutoPoll();
      _isSyncing = false;
      notifyListeners();
      return created;
    } catch (err) {
      _isSyncing = false;
      _syncError = err.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return null;
    }
  }

  Future<bool> inviteSpouse(String email) async {
    final book = activeBook;
    if (_cloudUser == null || book == null) return false;
    _isSyncing = true;
    _syncError = null;
    notifyListeners();
    try {
      final fresh = await _ensureFreshSession();
      final updated = await _syncService.inviteSpouseToBook(
        session: fresh,
        book: book,
        spouseEmail: email,
      );
      _familyBooks = [
        for (final b in _familyBooks) b.id == updated.id ? updated : b,
      ];
      await _persistCloudPrefs();
      _isSyncing = false;
      notifyListeners();
      return true;
    } catch (err) {
      _isSyncing = false;
      _syncError = err.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<bool> acceptInvitation(FamilyBook book) async {
    if (_cloudUser == null) return false;
    _isSyncing = true;
    _syncError = null;
    notifyListeners();
    try {
      final fresh = await _ensureFreshSession();
      final joined = await _syncService.acceptBookInvitation(
        session: fresh,
        book: book,
      );
      _familyBooks = [
        for (final b in _familyBooks) b.id == joined.id ? joined : b,
      ];
      _activeBookId = joined.id;
      await _syncService.upsertUserProfile(
        session: fresh,
        familyRole: _familyRole,
        activeBookId: joined.id,
      );
      await _pullActiveBookData(fresh);
      await _persistCloudPrefs();
      _startAutoPoll();
      _isSyncing = false;
      notifyListeners();
      return true;
    } catch (err) {
      _isSyncing = false;
      _syncError = err.toString().replaceFirst('Exception: ', '');
      notifyListeners();
      return false;
    }
  }

  Future<void> selectFamilyBook(FamilyBook book) async {
    if (_cloudUser == null) return;
    _activeBookId = book.id;
    await _persistCloudPrefs();
    _startAutoPoll();
    await syncNow();
  }

  Future<void> useLocalPersonalBook() async {
    _pollTimer?.cancel();
    _activeBookId = null;
    _syncError = null;
    await _persistCloudPrefs();
    notifyListeners();
  }

  Future<void> syncNow({bool silent = false}) async {
    if (!isUsingSharedCloudBook) return;
    if (!silent) {
      _isSyncing = true;
      _syncError = null;
      notifyListeners();
    }
    try {
      final fresh = await _ensureFreshSession();
      await _refreshBooksInternal(fresh);
      if (isUsingSharedCloudBook) {
        await _pullActiveBookData(fresh);
      }
      await _persistCloudPrefs();
      _lastSyncedAt = DateTime.now();
      _isSyncing = false;
      notifyListeners();
    } catch (err) {
      _isSyncing = false;
      if (!silent) {
        _syncError = err.toString().replaceFirst('Exception: ', '');
      }
      notifyListeners();
    }
  }

  Future<void> _pullActiveBookData(CloudUserSession session) async {
    final bookId = _activeBookId;
    if (bookId == null) return;
    final snap = await _syncService.fetchBookData(
      session: session,
      bookId: bookId,
    );
    _transactions
      ..clear()
      ..addAll(snap.transactions);
    _debts
      ..clear()
      ..addAll(snap.debts);
    _savingsGoals
      ..clear()
      ..addAll(snap.savingsGoals);
    _sortAll();
    _lastSyncedAt = DateTime.now();
    await _persist();
  }

  Future<void> _syncRun(Future<void> Function(CloudUserSession s, String bookId) op) async {
    if (!isUsingSharedCloudBook) return;
    final bookId = _activeBookId!;
    try {
      final fresh = await _ensureFreshSession();
      await op(fresh, bookId);
      _lastSyncedAt = DateTime.now();
      _syncError = null;
    } catch (err) {
      _syncError = err.toString().replaceFirst('Exception: ', '');
      notifyListeners();
    }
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
    String merchant = '',
  }) async {
    final now = DateTime.now();
    final tx = FinanceTransaction(
      id: _nextId('tx'),
      type: type,
      amount: amount,
      categoryId: categoryId,
      date: date,
      note: note.trim(),
      merchant: merchant.trim(),
      addedByUid: _currentAuthorUid,
      addedByName: _currentAuthorName,
      addedByRole: _familyRole,
      createdAt: now,
    );
    _transactions.add(tx);
    _sortAll();
    notifyListeners();
    await _persist();
    await _syncRun((s, bookId) =>
        _syncService.upsertTransaction(session: s, bookId: bookId, tx: tx));
    return tx;
  }

  Future<void> updateTransaction(FinanceTransaction updated) async {
    final idx = _transactions.indexWhere((t) => t.id == updated.id);
    if (idx == -1) return;
    _transactions[idx] = updated;
    _sortAll();
    notifyListeners();
    await _persist();
    await _syncRun((s, bookId) => _syncService.upsertTransaction(
        session: s, bookId: bookId, tx: updated));
  }

  Future<void> deleteTransaction(String id) async {
    _transactions.removeWhere((t) => t.id == id);
    notifyListeners();
    await _persist();
    await _syncRun((s, bookId) =>
        _syncService.deleteTransaction(session: s, bookId: bookId, txId: id));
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
      addedByUid: _currentAuthorUid,
      addedByName: _currentAuthorName,
      addedByRole: _familyRole,
    );
    _debts.add(record);
    _sortAll();
    notifyListeners();
    await _persist();
    await _syncRun((s, bookId) =>
        _syncService.upsertDebt(session: s, bookId: bookId, debt: record));
    return record;
  }

  Future<void> updateDebt(DebtRecord updated) async {
    final idx = _debts.indexWhere((d) => d.id == updated.id);
    if (idx == -1) return;
    _debts[idx] = updated;
    _sortAll();
    notifyListeners();
    await _persist();
    await _syncRun((s, bookId) =>
        _syncService.upsertDebt(session: s, bookId: bookId, debt: updated));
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

    final updatedDebt = current.copyWith(
      paidAmount: current.paidAmount + effectiveAmount,
      payments: [payment, ...current.payments],
    );
    _debts[idx] = updatedDebt;

    FinanceTransaction? linkedTx;
    if (alsoAddTransaction) {
      final isOwe = current.type == DebtType.owe;
      final defaultNote = isOwe
          ? 'Bayar hutang ke ${current.personName}'
          : 'Terima piutang dari ${current.personName}';
      linkedTx = FinanceTransaction(
        id: _nextId('tx'),
        type: isOwe ? TransactionType.expense : TransactionType.income,
        amount: effectiveAmount,
        categoryId: isOwe ? 'bayar_hutang' : 'terima_piutang',
        date: payDate,
        note: note.trim().isNotEmpty
            ? '$defaultNote (${note.trim()})'
            : defaultNote,
        addedByUid: _currentAuthorUid,
        addedByName: _currentAuthorName,
        addedByRole: _familyRole,
        createdAt: DateTime.now(),
      );
      _transactions.add(linkedTx);
    }

    _sortAll();
    notifyListeners();
    await _persist();
    await _syncRun((s, bookId) async {
      await _syncService.upsertDebt(
        session: s,
        bookId: bookId,
        debt: updatedDebt,
      );
      if (linkedTx != null) {
        await _syncService.upsertTransaction(
          session: s,
          bookId: bookId,
          tx: linkedTx,
        );
      }
    });
  }

  Future<void> deleteDebt(String id) async {
    _debts.removeWhere((d) => d.id == id);
    notifyListeners();
    await _persist();
    await _syncRun((s, bookId) =>
        _syncService.deleteDebt(session: s, bookId: bookId, debtId: id));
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
      addedByUid: _currentAuthorUid,
      addedByName: _currentAuthorName,
      addedByRole: _familyRole,
    );
    _savingsGoals.add(goal);
    _sortAll();
    notifyListeners();
    await _persist();
    await _syncRun((s, bookId) =>
        _syncService.upsertSavingsGoal(session: s, bookId: bookId, goal: goal));
    return goal;
  }

  Future<void> updateSavingsGoal(SavingsGoal updated) async {
    final idx = _savingsGoals.indexWhere((g) => g.id == updated.id);
    if (idx == -1) return;
    _savingsGoals[idx] = updated;
    _sortAll();
    notifyListeners();
    await _persist();
    await _syncRun((s, bookId) => _syncService.upsertSavingsGoal(
        session: s, bookId: bookId, goal: updated));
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

    final updatedGoal = current.copyWith(
      savedAmount: isDeposit
          ? current.savedAmount + effectiveAmount
          : current.savedAmount - effectiveAmount,
      entries: [entry, ...current.entries],
    );
    _savingsGoals[idx] = updatedGoal;

    FinanceTransaction? linkedTx;
    if (alsoAddTransaction) {
      final baseNote = isDeposit
          ? 'Setor tabungan: ${current.name}'
          : 'Tarik tabungan: ${current.name}';
      linkedTx = FinanceTransaction(
        id: _nextId('tx'),
        type: isDeposit ? TransactionType.expense : TransactionType.income,
        amount: effectiveAmount,
        categoryId: isDeposit ? 'tabungan_keluar' : 'tarik_tabungan',
        date: entryDate,
        note: note.trim().isNotEmpty ? '$baseNote (${note.trim()})' : baseNote,
        addedByUid: _currentAuthorUid,
        addedByName: _currentAuthorName,
        addedByRole: _familyRole,
        createdAt: DateTime.now(),
      );
      _transactions.add(linkedTx);
    }

    _sortAll();
    notifyListeners();
    await _persist();
    await _syncRun((s, bookId) async {
      await _syncService.upsertSavingsGoal(
        session: s,
        bookId: bookId,
        goal: updatedGoal,
      );
      if (linkedTx != null) {
        await _syncService.upsertTransaction(
          session: s,
          bookId: bookId,
          tx: linkedTx,
        );
      }
    });
  }

  Future<void> deleteSavingsGoal(String id) async {
    _savingsGoals.removeWhere((g) => g.id == id);
    notifyListeners();
    await _persist();
    await _syncRun((s, bookId) => _syncService.deleteSavingsGoal(
        session: s, bookId: bookId, goalId: id));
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
          addedByName: 'Suami',
          addedByRole: FamilyRoles.suami,
        ),
        FinanceTransaction(
          id: _nextId('tx'),
          type: TransactionType.expense,
          amount: 48000,
          categoryId: 'belanja',
          date: now,
          note: 'INDOMARET SUDIRMAN (Baca Nota)',
          merchant: 'INDOMARET SUDIRMAN',
          addedByName: 'Istri',
          addedByRole: FamilyRoles.istri,
        ),
        FinanceTransaction(
          id: _nextId('tx'),
          type: TransactionType.expense,
          amount: 30000,
          categoryId: 'transport',
          date: now,
          note: 'Bensin motor',
          addedByName: 'Suami',
          addedByRole: FamilyRoles.suami,
        ),
        FinanceTransaction(
          id: _nextId('tx'),
          type: TransactionType.expense,
          amount: 215000,
          categoryId: 'belanja',
          date: now.subtract(const Duration(days: 1)),
          note: 'Belanja dapur & sayur',
          addedByName: 'Istri',
          addedByRole: FamilyRoles.istri,
        ),
        FinanceTransaction(
          id: _nextId('tx'),
          type: TransactionType.expense,
          amount: 150000,
          categoryId: 'tagihan',
          date: now.subtract(const Duration(days: 2)),
          note: 'Paket data & listrik',
          addedByName: 'Suami',
          addedByRole: FamilyRoles.suami,
        ),
        FinanceTransaction(
          id: _nextId('tx'),
          type: TransactionType.income,
          amount: 650000,
          categoryId: 'usaha',
          date: now.subtract(const Duration(days: 1)),
          note: 'Pesanan kue & freelance',
          addedByName: 'Istri',
          addedByRole: FamilyRoles.istri,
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
          addedByName: 'Suami',
          addedByRole: FamilyRoles.suami,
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
          addedByName: 'Istri',
          addedByRole: FamilyRoles.istri,
        ),
      ]);

    _savingsGoals
      ..clear()
      ..addAll([
        SavingsGoal(
          id: _nextId('goal'),
          name: 'Dana Darurat Keluarga',
          targetAmount: 10000000,
          savedAmount: 3500000,
          iconId: 'darurat',
          createdAt: now.subtract(const Duration(days: 14)),
          targetDate: now.add(const Duration(days: 180)),
          note: 'Target 3x pengeluaran bulanan',
          addedByName: 'Suami',
          addedByRole: FamilyRoles.suami,
        ),
        SavingsGoal(
          id: _nextId('goal'),
          name: 'Liburan Keluarga',
          targetAmount: 8000000,
          savedAmount: 2250000,
          iconId: 'liburan',
          createdAt: now.subtract(const Duration(days: 7)),
          targetDate: now.add(const Duration(days: 120)),
          note: 'Nabung rutin tiap gajian',
          addedByName: 'Istri',
          addedByRole: FamilyRoles.istri,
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
