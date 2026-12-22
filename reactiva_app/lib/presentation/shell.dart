import 'package:flutter/material.dart';

import '../config/theme.dart';
import 'home_screen.dart';
import 'productos/productos_screen.dart';
import 'registros/registros_screen.dart';
import 'wallet/wallet_screen.dart';

/// Exactamente cuatro secciones. IndexedStack conserva filtros y formularios.
class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _index = 0;

  NavigationDestination _item(IconData icon, IconData selected, String label) => NavigationDestination(
      icon: Icon(icon, color: AppColors.muted),
      selectedIcon: Icon(selected, color: AppColors.blue),
      label: label);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: const [
        HomeScreen(),
        RegistrosScreen(),
        ProductosScreen(),
        WalletScreen(),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() => _index = i);
        },
        destinations: [
          _item(Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, 'Inicio'),
          _item(Icons.edit_note_outlined, Icons.edit_note_rounded, 'Registros'),
          _item(Icons.inventory_2_outlined, Icons.inventory_2_rounded, 'Productos'),
          _item(Icons.account_balance_wallet_outlined, Icons.account_balance_wallet_rounded, 'Wallet'),
        ],
      ),
    );
  }
}
