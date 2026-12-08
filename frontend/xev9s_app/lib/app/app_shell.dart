import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/realtime/realtime_providers.dart';
import '../features/notifications/application/unread_count_provider.dart';
import '../features/notifications/domain/notification_helpers.dart';
import '../features/profile/application/preferences_provider.dart';
import 'widgets/app_shell_navigation.dart';
import 'widgets/xev_app_bar.dart';

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  String _getScreenTitle(int index) {
    return switch (index) {
      0 => 'Dashboard',
      1 => 'Location',
      2 => 'Charging',
      3 => 'Controls',
      4 => 'Trips',
      5 => 'Driving & Energy',
      6 => 'Notifications',
      7 => 'Profile',
      _ => 'Dashboard',
    };
  }

  void _onDestinationSelected(int index) {
    navigationShell.goBranch(
      index,
      initialLocation: index == navigationShell.currentIndex,
    );
  }

  void _showMoreMenu(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.insights_outlined),
              title: const Text('Driving & Energy'),
              selected: navigationShell.currentIndex == 5,
              onTap: () {
                Navigator.of(ctx).pop();
                _onDestinationSelected(5);
              },
            ),
            ListTile(
              leading: const Icon(Icons.person_outline),
              title: const Text('Profile'),
              selected: navigationShell.currentIndex == 7,
              onTap: () {
                Navigator.of(ctx).pop();
                _onDestinationSelected(7);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(realtimeCoordinatorProvider);
    ref.watch(preferencesProvider);
    final unreadCount = ref.watch(unreadCountProvider);
    final badgeLabel = unreadBadgeLabel(unreadCount);
    final notificationsSemantics = unreadCount > 0
        ? 'Notifications, $unreadCount unread'
        : 'Notifications';
    final currentIndex = navigationShell.currentIndex;
    final routePath = GoRouterState.of(context).uri.path;
    final currentTitle = switch (routePath) {
      '/home/battery' => 'Battery Information',
      '/home/range' => 'Range Information',
      '/profile/preferences' => 'Preferences',
      '/profile/edit' => 'Edit Profile',
      _ => _getScreenTitle(currentIndex),
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 720;
        final appBar = XevAppBar(
          currentTitle: currentTitle,
          currentIndex: currentIndex,
          isWide: isWide,
          onNotificationTap: () => _onDestinationSelected(6),
          onLogoTap: () => _onDestinationSelected(0),
        );

        if (isWide) {
          return Scaffold(
            appBar: appBar,
            body: Row(
              children: [
                AppShellNavigationRail(
                  currentIndex: currentIndex,
                  badgeLabel: badgeLabel,
                  notificationsSemantics: notificationsSemantics,
                  onDestinationSelected: _onDestinationSelected,
                ),
                const VerticalDivider(thickness: 1, width: 1),
                Expanded(child: navigationShell),
              ],
            ),
          );
        }

        return Scaffold(
          appBar: appBar,
          body: navigationShell,
          bottomNavigationBar: AppShellBottomNavBar(
            navBarIndex: currentIndex < 5 ? currentIndex : 5,
            badgeLabel: badgeLabel,
            unreadCount: unreadCount,
            notificationsSemantics: notificationsSemantics,
            onDestinationSelected: _onDestinationSelected,
            onMoreTap: () => _showMoreMenu(context),
          ),
        );
      },
    );
  }
}
