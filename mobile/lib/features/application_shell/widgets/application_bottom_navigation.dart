import 'package:flutter/material.dart';

import '../../../core/design/app_colors.dart';
import '../../../localization/app_localizations.dart';
import '../models/application_tab.dart';

class ApplicationBottomNavigation extends StatelessWidget {
  const ApplicationBottomNavigation({
    required this.currentTab,
    required this.onTabSelected,
    super.key,
  });

  final ApplicationTab currentTab;
  final ValueChanged<ApplicationTab> onTabSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return NavigationBar(
      backgroundColor: Colors.white,
      indicatorColor: const Color(0xFFF8EACA),
      elevation: 0,
      selectedIndex: currentTab.index,
      onDestinationSelected: (index) {
        onTabSelected(ApplicationTab.values[index]);
      },
      destinations: [
        NavigationDestination(
          icon: Icon(ApplicationTab.dashboard.icon),
          selectedIcon: Icon(
            ApplicationTab.dashboard.selectedIcon,
            color: AppColors.primary,
          ),
          label: l10n.dashboard,
        ),
        NavigationDestination(
          icon: Icon(ApplicationTab.events.icon),
          selectedIcon: Icon(
            ApplicationTab.events.selectedIcon,
            color: AppColors.primary,
          ),
          label: l10n.events,
        ),
        NavigationDestination(
          icon: Icon(ApplicationTab.workers.icon),
          selectedIcon: Icon(
            ApplicationTab.workers.selectedIcon,
            color: AppColors.primary,
          ),
          label: l10n.workers,
        ),
        NavigationDestination(
          icon: Icon(ApplicationTab.finance.icon),
          selectedIcon: Icon(
            ApplicationTab.finance.selectedIcon,
            color: AppColors.primary,
          ),
          label: l10n.finance,
        ),
        NavigationDestination(
          icon: Icon(ApplicationTab.settings.icon),
          selectedIcon: Icon(
            ApplicationTab.settings.selectedIcon,
            color: AppColors.primary,
          ),
          label: l10n.settings,
        ),
      ],
    );
  }
}
