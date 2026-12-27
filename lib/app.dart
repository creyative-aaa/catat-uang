import 'package:material_ui/material_ui.dart';

import 'screens/debts_screen.dart';
import 'screens/home_screen.dart';
import 'screens/savings_screen.dart';
import 'screens/stats_screen.dart';
import 'state/finance_store.dart';
import 'widgets/debt_sheets.dart';
import 'widgets/savings_sheets.dart';
import 'widgets/transaction_sheet.dart';

class CatatUangApp extends StatefulWidget {
  const CatatUangApp({super.key, this.store});

  final FinanceStore? store;

  @override
  State<CatatUangApp> createState() => _CatatUangAppState();
}

class _CatatUangAppState extends State<CatatUangApp> {
  late final FinanceStore _store;
  late final bool _ownsStore;

  @override
  void initState() {
    super.initState();
    if (widget.store != null) {
      _store = widget.store!;
      _ownsStore = false;
    } else {
      _store = FinanceStore();
      _ownsStore = true;
      _store.load();
    }
  }

  @override
  void dispose() {
    if (_ownsStore) {
      _store.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseTheme = ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: const Color(0xFF0F766E),
        brightness: Brightness.light,
        surface: Colors.white,
      ),
      scaffoldBackgroundColor: const Color(0xFFF5F7FA),
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFFF5F7FA),
        foregroundColor: Color(0xFF0F172A),
        elevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xFF0F766E).withValues(alpha: 0.14),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected
                ? const Color(0xFF0F766E)
                : const Color(0xFF64748B),
          );
        }),
      ),
    );

    return MaterialApp(
      title: 'CatatUang',
      debugShowCheckedModeBanner: false,
      theme: baseTheme,
      home: _MainShell(store: _store),
    );
  }
}

class _MainShell extends StatefulWidget {
  const _MainShell({required this.store});

  final FinanceStore store;

  @override
  State<_MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<_MainShell> {
  int _tabIndex = 0;

  void _onFabPressed() {
    switch (_tabIndex) {
      case 2:
        showDebtFormSheet(context, store: widget.store);
      case 3:
        showSavingsGoalSheet(context, store: widget.store);
      default:
        showTransactionSheet(context, store: widget.store);
    }
  }

  String _fabLabel() {
    switch (_tabIndex) {
      case 2:
        return 'Hutang';
      case 3:
        return 'Target';
      default:
        return 'Catat';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        if (!widget.store.isLoaded) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }

        return Scaffold(
          body: IndexedStack(
            index: _tabIndex,
            children: [
              HomeScreen(
                store: widget.store,
                onJumpToTab: (idx) => setState(() => _tabIndex = idx),
              ),
              StatsScreen(store: widget.store),
              DebtsScreen(store: widget.store),
              SavingsScreen(store: widget.store),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _onFabPressed,
            elevation: 0,
            highlightElevation: 0,
            backgroundColor: const Color(0xFF0F766E),
            foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            icon: const Icon(Icons.add_rounded),
            label: Text(
              _fabLabel(),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _tabIndex,
            onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.account_balance_wallet_outlined),
                selectedIcon: Icon(
                  Icons.account_balance_wallet_rounded,
                  color: Color(0xFF0F766E),
                ),
                label: 'Beranda',
              ),
              NavigationDestination(
                icon: Icon(Icons.pie_chart_outline_rounded),
                selectedIcon: Icon(
                  Icons.pie_chart_rounded,
                  color: Color(0xFF0F766E),
                ),
                label: 'Statistik',
              ),
              NavigationDestination(
                icon: Icon(Icons.handshake_outlined),
                selectedIcon: Icon(
                  Icons.handshake_rounded,
                  color: Color(0xFF0F766E),
                ),
                label: 'Hutang',
              ),
              NavigationDestination(
                icon: Icon(Icons.savings_outlined),
                selectedIcon: Icon(
                  Icons.savings_rounded,
                  color: Color(0xFF0F766E),
                ),
                label: 'Tabungan',
              ),
            ],
          ),
        );
      },
    );
  }
}
