import 'package:flutter/material.dart';

import '../../core/refresh_bus.dart';
import '../bills/bills_screen.dart';
import '../budgets/budgets_screen.dart';
import '../home/home_wallet_list_screen.dart';
import '../plans/plans_screen.dart';
import '../wallets/wallets_screen.dart';

/// Kerangka utama: Beranda + Anggaran + Kelola + Tagihan + Rencana.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _index = 0;
  final _homeKey = GlobalKey<HomeWalletListScreenState>();
  final _budgetsKey = GlobalKey<BudgetsScreenState>();
  final _walletsKey = GlobalKey<WalletsScreenState>();
  final _billsKey = GlobalKey<BillsScreenState>();
  final _plansKey = GlobalKey<PlansScreenState>();

  @override
  void initState() {
    super.initState();
    refreshBus.addListener(_refreshAll);
  }

  @override
  void dispose() {
    refreshBus.removeListener(_refreshAll);
    super.dispose();
  }

  void _refreshAll() {
    _homeKey.currentState?.reload();
    _budgetsKey.currentState?.reload();
    _walletsKey.currentState?.reload();
    _billsKey.currentState?.reload();
    _plansKey.currentState?.reload();
  }

  void _select(int i) {
    setState(() => _index = i);
    if (i == 0) _homeKey.currentState?.reload();
    if (i == 1) _budgetsKey.currentState?.reload();
    if (i == 2) _walletsKey.currentState?.reload();
    if (i == 3) _billsKey.currentState?.reload();
    if (i == 4) _plansKey.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          HomeWalletListScreen(key: _homeKey),
          BudgetsScreen(key: _budgetsKey),
          WalletsScreen(key: _walletsKey),
          BillsScreen(key: _billsKey),
          PlansScreen(key: _plansKey),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _select,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.pie_chart_outline),
            selectedIcon: Icon(Icons.pie_chart),
            label: 'Anggaran',
          ),
          NavigationDestination(
            icon: Icon(Icons.wallet_outlined),
            selectedIcon: Icon(Icons.wallet),
            label: 'Kelola',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Tagihan',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_outlined),
            selectedIcon: Icon(Icons.event),
            label: 'Rencana',
          ),
        ],
      ),
    );
  }
}
