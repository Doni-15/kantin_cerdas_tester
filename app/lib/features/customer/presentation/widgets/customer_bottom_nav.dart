import 'package:flutter/material.dart';

import 'package:kantin_cerdas/theme/kc_theme_exports.dart';

/// Empat destinasi root navigasi Customer (simetris di kiri & kanan FAB robot).
enum CustomerRootTab {
  home('Beranda', Icons.home_outlined, Icons.home_rounded),
  search('Cari', Icons.search_rounded, Icons.search_rounded),
  orders('Pesanan', Icons.receipt_long_outlined, Icons.receipt_long_rounded),
  profile('Profil', Icons.person_outline_rounded, Icons.person_rounded);

  const CustomerRootTab(this.label, this.icon, this.activeIcon);

  final String label;
  final IconData icon;
  final IconData activeIcon;
}

/// Shell root Customer dengan `BottomAppBar` + `CircularNotchedRectangle` dan
/// FAB robot `Icons.smart_toy_rounded` pada posisi `centerDocked` tanpa label visual.
///
/// Hanya digunakan pada layar root (Beranda, Cari, Pesanan, Profil),
/// bukan pada subhalaman detail.
class CustomerRootScaffold extends StatelessWidget {
  const CustomerRootScaffold({
    super.key,
    required this.currentTab,
    required this.onSelectTab,
    required this.onOpenAssistant,
    required this.body,
    this.appBar,
  });

  final CustomerRootTab currentTab;
  final ValueChanged<CustomerRootTab> onSelectTab;
  final VoidCallback onOpenAssistant;
  final Widget body;
  final PreferredSizeWidget? appBar;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: appBar,
      body: body,
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      floatingActionButton: Semantics(
        button: true,
        label: 'Food Assistant',
        child: FloatingActionButton(
          onPressed: onOpenAssistant,
          tooltip: 'Food Assistant',
          shape: const CircleBorder(),
          child: const Icon(
            Icons.smart_toy_rounded,
            semanticLabel: 'Food Assistant',
          ),
        ),
      ),
      bottomNavigationBar: BottomAppBar(
        color: colors.surfaceContainerLow,
        surfaceTintColor: colors.surfaceContainerLow,
        shape: const CircularNotchedRectangle(),
        notchMargin: 6,
        padding: const EdgeInsets.symmetric(horizontal: KcSpacing.xs),
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              Expanded(
                child: _NavTabButton(
                  tab: CustomerRootTab.home,
                  selected: currentTab == CustomerRootTab.home,
                  onTap: () => onSelectTab(CustomerRootTab.home),
                ),
              ),
              Expanded(
                child: _NavTabButton(
                  tab: CustomerRootTab.search,
                  selected: currentTab == CustomerRootTab.search,
                  onTap: () => onSelectTab(CustomerRootTab.search),
                ),
              ),
              // Ruang simetris di tengah untuk notch FAB robot (~56dp).
              const SizedBox(width: 64),
              Expanded(
                child: _NavTabButton(
                  tab: CustomerRootTab.orders,
                  selected: currentTab == CustomerRootTab.orders,
                  onTap: () => onSelectTab(CustomerRootTab.orders),
                ),
              ),
              Expanded(
                child: _NavTabButton(
                  tab: CustomerRootTab.profile,
                  selected: currentTab == CustomerRootTab.profile,
                  onTap: () => onSelectTab(CustomerRootTab.profile),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavTabButton extends StatelessWidget {
  const _NavTabButton({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final CustomerRootTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final textTheme = theme.textTheme;
    final fg = selected ? colors.primary : colors.onSurfaceVariant;

    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KcRadius.control),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: KcSizes.minimumTouchTarget,
            minHeight: KcSizes.minimumTouchTarget,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(selected ? tab.activeIcon : tab.icon, color: fg, size: 22),
              const SizedBox(height: 2),
              Text(
                tab.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: textTheme.labelMedium?.copyWith(
                  color: fg,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
