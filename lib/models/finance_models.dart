import 'package:material_ui/material_ui.dart';

enum TransactionType { expense, income }

enum DebtType {
  /// Uang yang harus saya bayar ke orang lain
  owe,

  /// Uang orang lain yang harus dibayar ke saya (piutang)
  owedToMe,
}

class CategoryOption {
  const CategoryOption({
    required this.id,
    required this.label,
    required this.icon,
    required this.color,
    required this.type,
  });

  final String id;
  final String label;
  final IconData icon;
  final Color color;
  final TransactionType type;
}

class FinanceCategories {
  static const List<CategoryOption> expense = [
    CategoryOption(
      id: 'makan',
      label: 'Makan & Minum',
      icon: Icons.restaurant_rounded,
      color: Color(0xFFEA580C),
      type: TransactionType.expense,
    ),
    CategoryOption(
      id: 'transport',
      label: 'Transportasi',
      icon: Icons.directions_car_rounded,
      color: Color(0xFF2563EB),
      type: TransactionType.expense,
    ),
    CategoryOption(
      id: 'belanja',
      label: 'Belanja',
      icon: Icons.shopping_bag_rounded,
      color: Color(0xFFDB2777),
      type: TransactionType.expense,
    ),
    CategoryOption(
      id: 'tagihan',
      label: 'Tagihan & Pulsa',
      icon: Icons.receipt_long_rounded,
      color: Color(0xFF7C3AED),
      type: TransactionType.expense,
    ),
    CategoryOption(
      id: 'kesehatan',
      label: 'Kesehatan',
      icon: Icons.favorite_rounded,
      color: Color(0xFFDC2626),
      type: TransactionType.expense,
    ),
    CategoryOption(
      id: 'hiburan',
      label: 'Hiburan',
      icon: Icons.movie_rounded,
      color: Color(0xFF0891B2),
      type: TransactionType.expense,
    ),
    CategoryOption(
      id: 'tabungan_keluar',
      label: 'Setor Tabungan',
      icon: Icons.savings_rounded,
      color: Color(0xFFD97706),
      type: TransactionType.expense,
    ),
    CategoryOption(
      id: 'bayar_hutang',
      label: 'Bayar Hutang',
      icon: Icons.handshake_rounded,
      color: Color(0xFF9333EA),
      type: TransactionType.expense,
    ),
    CategoryOption(
      id: 'lainnya_keluar',
      label: 'Lainnya',
      icon: Icons.more_horiz_rounded,
      color: Color(0xFF64748B),
      type: TransactionType.expense,
    ),
  ];

  static const List<CategoryOption> income = [
    CategoryOption(
      id: 'gaji',
      label: 'Gaji',
      icon: Icons.work_rounded,
      color: Color(0xFF059669),
      type: TransactionType.income,
    ),
    CategoryOption(
      id: 'usaha',
      label: 'Usaha / Freelance',
      icon: Icons.storefront_rounded,
      color: Color(0xFF0D9488),
      type: TransactionType.income,
    ),
    CategoryOption(
      id: 'bonus',
      label: 'Bonus / Hadiah',
      icon: Icons.card_giftcard_rounded,
      color: Color(0xFF16A34A),
      type: TransactionType.income,
    ),
    CategoryOption(
      id: 'terima_piutang',
      label: 'Terima Piutang',
      icon: Icons.payments_rounded,
      color: Color(0xFF0284C7),
      type: TransactionType.income,
    ),
    CategoryOption(
      id: 'tarik_tabungan',
      label: 'Tarik Tabungan',
      icon: Icons.account_balance_wallet_rounded,
      color: Color(0xFFD97706),
      type: TransactionType.income,
    ),
    CategoryOption(
      id: 'lainnya_masuk',
      label: 'Lainnya',
      icon: Icons.add_circle_outline_rounded,
      color: Color(0xFF475569),
      type: TransactionType.income,
    ),
  ];

  static List<CategoryOption> forType(TransactionType type) =>
      type == TransactionType.expense ? expense : income;

  static CategoryOption findById(String id, TransactionType type) {
    final list = forType(type);
    for (final item in list) {
      if (item.id == id) return item;
    }
    return list.last;
  }
}

class FinanceTransaction {
  const FinanceTransaction({
    required this.id,
    required this.type,
    required this.amount,
    required this.categoryId,
    required this.date,
    this.note = '',
  });

  final String id;
  final TransactionType type;
  final int amount;
  final String categoryId;
  final DateTime date;
  final String note;

  CategoryOption get category => FinanceCategories.findById(categoryId, type);

  FinanceTransaction copyWith({
    String? id,
    TransactionType? type,
    int? amount,
    String? categoryId,
    DateTime? date,
    String? note,
  }) {
    return FinanceTransaction(
      id: id ?? this.id,
      type: type ?? this.type,
      amount: amount ?? this.amount,
      categoryId: categoryId ?? this.categoryId,
      date: date ?? this.date,
      note: note ?? this.note,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'amount': amount,
        'categoryId': categoryId,
        'date': date.toIso8601String(),
        'note': note,
      };

  factory FinanceTransaction.fromJson(Map<String, dynamic> json) {
    final typeName = json['type'] as String? ?? 'expense';
    final type = typeName == 'income'
        ? TransactionType.income
        : TransactionType.expense;
    return FinanceTransaction(
      id: json['id'] as String? ?? '',
      type: type,
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      categoryId: json['categoryId'] as String? ??
          (type == TransactionType.expense ? 'lainnya_keluar' : 'lainnya_masuk'),
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      note: json['note'] as String? ?? '',
    );
  }
}

class DebtPayment {
  const DebtPayment({
    required this.id,
    required this.amount,
    required this.date,
    this.note = '',
  });

  final String id;
  final int amount;
  final DateTime date;
  final String note;

  Map<String, dynamic> toJson() => {
        'id': id,
        'amount': amount,
        'date': date.toIso8601String(),
        'note': note,
      };

  factory DebtPayment.fromJson(Map<String, dynamic> json) {
    return DebtPayment(
      id: json['id'] as String? ?? '',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      note: json['note'] as String? ?? '',
    );
  }
}

class DebtRecord {
  const DebtRecord({
    required this.id,
    required this.personName,
    required this.type,
    required this.totalAmount,
    required this.paidAmount,
    required this.createdAt,
    this.dueDate,
    this.note = '',
    this.payments = const [],
  });

  final String id;
  final String personName;
  final DebtType type;
  final int totalAmount;
  final int paidAmount;
  final DateTime createdAt;
  final DateTime? dueDate;
  final String note;
  final List<DebtPayment> payments;

  int get remainingAmount =>
      (totalAmount - paidAmount).clamp(0, totalAmount);

  bool get isSettled => remainingAmount == 0 && totalAmount > 0;

  double get progress =>
      totalAmount <= 0 ? 0 : (paidAmount / totalAmount).clamp(0.0, 1.0);

  bool get isOverdue {
    if (isSettled || dueDate == null) return false;
    final today = DateTime.now();
    final todayOnly = DateTime(today.year, today.month, today.day);
    final dueOnly = DateTime(dueDate!.year, dueDate!.month, dueDate!.day);
    return dueOnly.isBefore(todayOnly);
  }

  DebtRecord copyWith({
    String? id,
    String? personName,
    DebtType? type,
    int? totalAmount,
    int? paidAmount,
    DateTime? createdAt,
    DateTime? dueDate,
    bool clearDueDate = false,
    String? note,
    List<DebtPayment>? payments,
  }) {
    return DebtRecord(
      id: id ?? this.id,
      personName: personName ?? this.personName,
      type: type ?? this.type,
      totalAmount: totalAmount ?? this.totalAmount,
      paidAmount: paidAmount ?? this.paidAmount,
      createdAt: createdAt ?? this.createdAt,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      note: note ?? this.note,
      payments: payments ?? this.payments,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'personName': personName,
        'type': type.name,
        'totalAmount': totalAmount,
        'paidAmount': paidAmount,
        'createdAt': createdAt.toIso8601String(),
        'dueDate': dueDate?.toIso8601String(),
        'note': note,
        'payments': payments.map((p) => p.toJson()).toList(),
      };

  factory DebtRecord.fromJson(Map<String, dynamic> json) {
    final typeName = json['type'] as String? ?? 'owe';
    final rawPayments = json['payments'] as List<dynamic>? ?? const [];
    return DebtRecord(
      id: json['id'] as String? ?? '',
      personName: json['personName'] as String? ?? '',
      type: typeName == 'owedToMe' ? DebtType.owedToMe : DebtType.owe,
      totalAmount: (json['totalAmount'] as num?)?.toInt() ?? 0,
      paidAmount: (json['paidAmount'] as num?)?.toInt() ?? 0,
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
      dueDate: json['dueDate'] != null
          ? DateTime.tryParse(json['dueDate'] as String)
          : null,
      note: json['note'] as String? ?? '',
      payments: rawPayments
          .whereType<Map<String, dynamic>>()
          .map(DebtPayment.fromJson)
          .toList(),
    );
  }
}

class SavingsEntry {
  const SavingsEntry({
    required this.id,
    required this.amount,
    required this.isDeposit,
    required this.date,
    this.note = '',
  });

  final String id;
  final int amount;
  final bool isDeposit;
  final DateTime date;
  final String note;

  Map<String, dynamic> toJson() => {
        'id': id,
        'amount': amount,
        'isDeposit': isDeposit,
        'date': date.toIso8601String(),
        'note': note,
      };

  factory SavingsEntry.fromJson(Map<String, dynamic> json) {
    return SavingsEntry(
      id: json['id'] as String? ?? '',
      amount: (json['amount'] as num?)?.toInt() ?? 0,
      isDeposit: json['isDeposit'] as bool? ?? true,
      date: DateTime.tryParse(json['date'] as String? ?? '') ?? DateTime.now(),
      note: json['note'] as String? ?? '',
    );
  }
}

class SavingsIconOption {
  const SavingsIconOption({
    required this.id,
    required this.label,
    required this.icon,
    required this.color,
  });

  final String id;
  final String label;
  final IconData icon;
  final Color color;
}

class SavingsIcons {
  static const List<SavingsIconOption> all = [
    SavingsIconOption(
      id: 'darurat',
      label: 'Dana Darurat',
      icon: Icons.shield_rounded,
      color: Color(0xFF0F766E),
    ),
    SavingsIconOption(
      id: 'gadget',
      label: 'Gadget',
      icon: Icons.phone_iphone_rounded,
      color: Color(0xFF2563EB),
    ),
    SavingsIconOption(
      id: 'liburan',
      label: 'Liburan',
      icon: Icons.flight_takeoff_rounded,
      color: Color(0xFF0891B2),
    ),
    SavingsIconOption(
      id: 'rumah',
      label: 'Rumah',
      icon: Icons.home_rounded,
      color: Color(0xFFD97706),
    ),
    SavingsIconOption(
      id: 'kendaraan',
      label: 'Kendaraan',
      icon: Icons.two_wheeler_rounded,
      color: Color(0xFF7C3AED),
    ),
    SavingsIconOption(
      id: 'pendidikan',
      label: 'Pendidikan',
      icon: Icons.school_rounded,
      color: Color(0xFFDB2777),
    ),
    SavingsIconOption(
      id: 'umum',
      label: 'Tabungan',
      icon: Icons.savings_rounded,
      color: Color(0xFF16A34A),
    ),
  ];

  static SavingsIconOption findById(String id) {
    for (final item in all) {
      if (item.id == id) return item;
    }
    return all.last;
  }
}

class SavingsGoal {
  const SavingsGoal({
    required this.id,
    required this.name,
    required this.targetAmount,
    required this.savedAmount,
    required this.iconId,
    required this.createdAt,
    this.targetDate,
    this.note = '',
    this.entries = const [],
  });

  final String id;
  final String name;
  final int targetAmount;
  final int savedAmount;
  final String iconId;
  final DateTime createdAt;
  final DateTime? targetDate;
  final String note;
  final List<SavingsEntry> entries;

  SavingsIconOption get iconOption => SavingsIcons.findById(iconId);

  int get remainingAmount =>
      targetAmount > savedAmount ? targetAmount - savedAmount : 0;

  bool get isReached => targetAmount > 0 && savedAmount >= targetAmount;

  double get progress =>
      targetAmount <= 0 ? 0 : (savedAmount / targetAmount).clamp(0.0, 1.0);

  SavingsGoal copyWith({
    String? id,
    String? name,
    int? targetAmount,
    int? savedAmount,
    String? iconId,
    DateTime? createdAt,
    DateTime? targetDate,
    bool clearTargetDate = false,
    String? note,
    List<SavingsEntry>? entries,
  }) {
    return SavingsGoal(
      id: id ?? this.id,
      name: name ?? this.name,
      targetAmount: targetAmount ?? this.targetAmount,
      savedAmount: savedAmount ?? this.savedAmount,
      iconId: iconId ?? this.iconId,
      createdAt: createdAt ?? this.createdAt,
      targetDate: clearTargetDate ? null : (targetDate ?? this.targetDate),
      note: note ?? this.note,
      entries: entries ?? this.entries,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'targetAmount': targetAmount,
        'savedAmount': savedAmount,
        'iconId': iconId,
        'createdAt': createdAt.toIso8601String(),
        'targetDate': targetDate?.toIso8601String(),
        'note': note,
        'entries': entries.map((e) => e.toJson()).toList(),
      };

  factory SavingsGoal.fromJson(Map<String, dynamic> json) {
    final rawEntries = json['entries'] as List<dynamic>? ?? const [];
    return SavingsGoal(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      targetAmount: (json['targetAmount'] as num?)?.toInt() ?? 0,
      savedAmount: (json['savedAmount'] as num?)?.toInt() ?? 0,
      iconId: json['iconId'] as String? ?? 'umum',
      createdAt:
          DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now(),
      targetDate: json['targetDate'] != null
          ? DateTime.tryParse(json['targetDate'] as String)
          : null,
      note: json['note'] as String? ?? '',
      entries: rawEntries
          .whereType<Map<String, dynamic>>()
          .map(SavingsEntry.fromJson)
          .toList(),
    );
  }
}
