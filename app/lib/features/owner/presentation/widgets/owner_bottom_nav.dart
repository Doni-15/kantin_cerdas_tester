import 'package:flutter/material.dart';

/// Empat destinasi root navigasi Owner yang datar dan sejajar
/// (tanpa notch dan tanpa FAB robot).
enum OwnerRootTab {
  home('Beranda', Icons.home_outlined, Icons.home_rounded),
  orders('Pesanan', Icons.receipt_long_outlined, Icons.receipt_long_rounded),
  menu('Menu', Icons.restaurant_menu_outlined, Icons.restaurant_menu_rounded),
  stall('Kantin', Icons.storefront_outlined, Icons.storefront_rounded);

  const OwnerRootTab(this.label, this.icon, this.activeIcon);

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// Shell root navigasi Owner (`NavigationBar` 4 tab datar, tanpa notch,
/// tanpa FAB robot). `floatingActionButton` opsional hanya untuk FAB `+`
/// pada daftar Menu Aktif.
class OwnerRootScaffold extends StatelessWidget {
  const OwnerRootScaffold({
    super.key,
    required this.currentTab,
    required this.onSelectTab,
    required this.body,
    this.floatingActionButton,
  });

  final OwnerRootTab currentTab;
  final ValueChanged<OwnerRootTab> onSelectTab;
  final Widget body;
  final Widget? floatingActionButton;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      body: body,
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentTab.index,
        onDestinationSelected: (index) =>
            onSelectTab(OwnerRootTab.values[index]),
        destinations: [
          for (final tab in OwnerRootTab.values)
            NavigationDestination(
              icon: Icon(tab.icon),
              selectedIcon: Icon(tab.activeIcon),
              label: tab.label,
            ),
        ],
      ),
    );
  }
}
