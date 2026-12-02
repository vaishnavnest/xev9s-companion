import 'package:material_ui/material_ui.dart';

/// Wide-screen navigation rail for [AppShell] with 8 destinations and
/// accessibility badge on Notifications.
class AppShellNavigationRail extends StatelessWidget {
  const AppShellNavigationRail({
    super.key,
    required this.currentIndex,
    required this.badgeLabel,
    required this.notificationsSemantics,
    required this.onDestinationSelected,
  });

  final int currentIndex;
  final String badgeLabel;
  final String notificationsSemantics;
  final ValueChanged<int> onDestinationSelected;

  @override
  Widget build(BuildContext context) {
    return NavigationRail(
      selectedIndex: currentIndex,
      onDestinationSelected: onDestinationSelected,
      labelType: NavigationRailLabelType.all,
      destinations: [
        const NavigationRailDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home),
          label: Text('Home'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.location_on_outlined),
          selectedIcon: Icon(Icons.location_on),
          label: Text('Location'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.bolt_outlined),
          selectedIcon: Icon(Icons.bolt),
          label: Text('Charging'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.tune_outlined),
          selectedIcon: Icon(Icons.tune),
          label: Text('Controls'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.route_outlined),
          selectedIcon: Icon(Icons.route),
          label: Text('Trips'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.insights_outlined),
          selectedIcon: Icon(Icons.insights),
          label: Text('Driving & Energy'),
        ),
        NavigationRailDestination(
          icon: Semantics(
            label: notificationsSemantics,
            child: Badge(
              isLabelVisible: badgeLabel.isNotEmpty,
              label: Text(badgeLabel),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          selectedIcon: Semantics(
            label: notificationsSemantics,
            child: Badge(
              isLabelVisible: badgeLabel.isNotEmpty,
              label: Text(badgeLabel),
              child: const Icon(Icons.notifications),
            ),
          ),
          label: const Text('Notifications'),
        ),
        const NavigationRailDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: Text('Profile'),
        ),
      ],
    );
  }
}

/// Narrow-screen bottom navigation bar for [AppShell] with 5 primary
/// destinations and a "More" overflow trigger.
class AppShellBottomNavBar extends StatelessWidget {
  const AppShellBottomNavBar({
    super.key,
    required this.navBarIndex,
    required this.badgeLabel,
    required this.unreadCount,
    required this.notificationsSemantics,
    required this.onDestinationSelected,
    required this.onMoreTap,
  });

  final int navBarIndex;
  final String badgeLabel;
  final int unreadCount;
  final String notificationsSemantics;
  final ValueChanged<int> onDestinationSelected;
  final VoidCallback onMoreTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final navTopBorder = isDark
        ? const Color(0xFF00C49F).withValues(alpha: 0.22)
        : const Color(0xFF007A78).withValues(alpha: 0.14);

    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: navTopBorder)),
      ),
      child: NavigationBar(
        selectedIndex: navBarIndex,
        onDestinationSelected: (index) {
          if (index < 5) {
            onDestinationSelected(index);
          } else {
            onMoreTap();
          }
        },
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          const NavigationDestination(
            icon: Icon(Icons.location_on_outlined),
            selectedIcon: Icon(Icons.location_on),
            label: 'Location',
          ),
          const NavigationDestination(
            icon: Icon(Icons.bolt_outlined),
            selectedIcon: Icon(Icons.bolt),
            label: 'Charging',
          ),
          const NavigationDestination(
            icon: Icon(Icons.tune_outlined),
            selectedIcon: Icon(Icons.tune),
            label: 'Controls',
          ),
          const NavigationDestination(
            icon: Icon(Icons.route_outlined),
            selectedIcon: Icon(Icons.route),
            label: 'Trips',
          ),
          NavigationDestination(
            icon: Semantics(
              label: unreadCount > 0 ? 'More, $notificationsSemantics' : 'More',
              child: Badge(
                isLabelVisible: badgeLabel.isNotEmpty,
                label: Text(badgeLabel),
                child: const Icon(Icons.more_horiz_outlined),
              ),
            ),
            selectedIcon: Semantics(
              label: unreadCount > 0 ? 'More, $notificationsSemantics' : 'More',
              child: Badge(
                isLabelVisible: badgeLabel.isNotEmpty,
                label: Text(badgeLabel),
                child: const Icon(Icons.more_horiz),
              ),
            ),
            label: 'More',
          ),
        ],
      ),
    );
  }
}
