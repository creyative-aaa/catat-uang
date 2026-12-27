import 'package:catat_uang/app.dart';
import 'package:catat_uang/models/finance_models.dart';
import 'package:catat_uang/state/finance_store.dart';
import 'package:catat_uang/utils/formatters.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('IdFormatters', () {
    test('formats Rupiah with dots and optional sign', () {
      expect(IdFormatters.rupiah(0), 'Rp 0');
      expect(IdFormatters.rupiah(25000), 'Rp 25.000');
      expect(IdFormatters.rupiah(1250000), 'Rp 1.250.000');
      expect(IdFormatters.rupiah(-50000), '-Rp 50.000');
      expect(IdFormatters.rupiah(50000, showSign: true), '+Rp 50.000');
      expect(IdFormatters.parseRupiahInput('Rp 1.250.000'), 1250000);
    });
  });

  group('FinanceStore', () {
    test('tracks transactions, debts, savings, and persists across reload', () async {
      final store = FinanceStore();
      await store.load();

      await store.addTransaction(
        type: TransactionType.income,
        amount: 1000000,
        categoryId: 'gaji',
        date: DateTime(2026, 12, 27),
        note: 'Gaji mingguan',
      );
      await store.addTransaction(
        type: TransactionType.expense,
        amount: 150000,
        categoryId: 'makan',
        date: DateTime(2026, 12, 27),
        note: 'Makan bareng',
      );

      expect(store.totalBalance, 850000);
      expect(store.expenseBreakdown(store.transactions).first.total, 150000);

      // Debt + partial payment with automatic cashflow entry
      final debt = await store.addDebt(
        personName: 'Andi',
        type: DebtType.owe,
        totalAmount: 300000,
        note: 'Pinjam sementara',
      );
      expect(store.totalRemainingOwe, 300000);

      await store.recordDebtPayment(
        debtId: debt.id,
        amount: 100000,
        alsoAddTransaction: true,
      );
      expect(store.totalRemainingOwe, 200000);
      expect(store.totalBalance, 750000);

      // Savings goal + deposit + withdraw
      final goal = await store.addSavingsGoal(
        name: 'Dana Darurat',
        targetAmount: 2000000,
        initialSaved: 500000,
        iconId: 'darurat',
      );
      await store.adjustSavings(
        goalId: goal.id,
        amount: 250000,
        isDeposit: true,
        alsoAddTransaction: true,
      );
      expect(store.totalSavings, 750000);
      expect(store.totalBalance, 500000);

      await store.adjustSavings(
        goalId: goal.id,
        amount: 50000,
        isDeposit: false,
        alsoAddTransaction: false,
      );
      expect(store.totalSavings, 700000);

      // Reload from SharedPreferences to verify persistence
      final reloaded = FinanceStore();
      await reloaded.load();
      expect(reloaded.transactions.length, 4);
      expect(reloaded.totalBalance, 500000);
      expect(reloaded.totalRemainingOwe, 200000);
      expect(reloaded.totalSavings, 700000);
    });
  });

  group('CatatUangApp widget', () {
    testWidgets('renders all 4 navigation tabs and sample data', (tester) async {
      final store = FinanceStore();
      await store.load();
      await store.loadSampleData();

      await tester.pumpWidget(CatatUangApp(store: store));
      await tester.pumpAndSettle();

      // Beranda
      expect(find.text('CatatUang'), findsOneWidget);
      expect(find.text('Total Saldo Bersih'), findsOneWidget);

      // Statistik
      await tester.tap(find.text('Statistik'));
      await tester.pumpAndSettle();
      expect(find.text('Statistik & Grafik'), findsOneWidget);
      expect(find.text('Pengeluaran per Kategori'), findsOneWidget);

      // Hutang
      await tester.tap(find.text('Hutang'));
      await tester.pumpAndSettle();
      expect(find.text('Hutang & Piutang'), findsOneWidget);
      expect(find.text('Raka'), findsOneWidget);

      // Tabungan
      await tester.tap(find.text('Tabungan').last);
      await tester.pumpAndSettle();
      expect(find.text('Tabungan & Target'), findsOneWidget);
      expect(find.text('Dana Darurat'), findsOneWidget);
      expect(find.byIcon(Icons.add_rounded), findsWidgets);
    });
  });
}
