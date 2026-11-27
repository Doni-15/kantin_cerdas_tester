import 'package:flutter/material.dart';

/// Empat destinasi root navigasi Admin yang datar dan sama rata
/// (`UI-ADMIN-001`): Beranda, Pengajuan, Pengguna, Kantin — TANPA FAB.
enum AdminRootTab {
  home('Beranda', Icons.home_outlined, Icons.home_rounded),
  applications(
    'Pengajuan',
    Icons.assignment_outlined,
    Icons.assignment_rounded,
  ),
  users('Pengguna', Icons.people_outline_rounded, Icons.people_rounded),
  stalls('Kantin', Icons.storefront_outlined, Icons.storefront_rounded);

  const AdminRootTab(this.label, this.icon, this.activeIcon);

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// Shell root navigasi Admin (`NavigationBar` 4 tab datar sama rata,
/// TANPA notch dan TANPA FloatingActionButton).
class AdminRootScaffold extends StatelessWidget {
  const AdminRootScaffold({
    super.key,
    required this.currentTab,
    required this.onSelectTab,
    required this.body,
  });

  final AdminRootTab currentTab;
  final ValueChanged<AdminRootTab> onSelectTab;
  final Widget body;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: currentTab.index,
        onDestinationSelected: (index) =>
            onSelectTab(AdminRootTab.values[index]),
        destinations: [
          for (final tab in AdminRootTab.values)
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
