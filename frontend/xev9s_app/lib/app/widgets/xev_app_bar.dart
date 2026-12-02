import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../features/notifications/application/unread_count_provider.dart';
import '../../features/notifications/domain/notification_helpers.dart';
import '../../features/vehicles/application/vehicles_controller.dart';
import '../../features/vehicles/presentation/vehicle_switcher_sheet.dart';
import '../../shared/widgets/xev_logo.dart';
import 'vehicle_switcher_pill.dart';

/// Responsive application bar for the XEV 9S Companion app.
class XevAppBar extends ConsumerWidget implements PreferredSizeWidget {
  const XevAppBar({
    super.key,
    required this.currentTitle,
    required this.currentIndex,
    required this.onNotificationTap,
    this.onLogoTap,
    this.isWide = false,
  });

  final String currentTitle;
  final int currentIndex;
  final VoidCallback onNotificationTap;
  final VoidCallback? onLogoTap;
  final bool isWide;

  @override
  Size get preferredSize => Size.fromHeight(isWide ? 64.0 : 56.0);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final currentVehicle = ref.watch(currentVehicleProvider);
    final unreadCount = ref.watch(unreadCountProvider);
    final badgeLabel = unreadBadgeLabel(unreadCount);
    final notificationsSemantics = unreadCount > 0
        ? 'Notifications, $unreadCount unread'
        : 'Notifications';

    final isNotificationsActive = currentIndex == 6;
    final bottomBorderColor = isDark
        ? AppTheme.accentColor.withValues(alpha: 0.22)
        : AppTheme.primaryColor.withValues(alpha: 0.14);
    final appBarBg = isDark ? const Color(0xFF030D11) : const Color(0xFFF9FBFC);

    final leadingWidget = Center(
      child: Tooltip(
        message: 'Go to Dashboard',
        child: InkWell(
          onTap: onLogoTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: isWide ? 6.0 : 4.0,
              vertical: 4.0,
            ),
            child: XevAppLogo(height: isWide ? 30 : 24),
          ),
        ),
      ),
    );

    final titleWidget = isWide
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'XEV 9S',
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 16,
                  letterSpacing: 1.4,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(width: 14),
              Container(
                width: 1,
                height: 20,
                color: theme.colorScheme.outlineVariant.withValues(alpha: 0.45),
              ),
              const SizedBox(width: 14),
              Text(
                currentTitle,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          )
        : Text(
            currentTitle,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              letterSpacing: 0.1,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          );

    return AppBar(
      elevation: 0,
      scrolledUnderElevation: 0,
      backgroundColor: appBarBg,
      leading: leadingWidget,
      leadingWidth: isWide ? 64.0 : 48.0,
      titleSpacing: isWide ? null : 4.0,
      centerTitle: false,
      title: titleWidget,
      bottom: PreferredSize(
        preferredSize: const Size.fromHeight(1.0),
        child: Container(color: bottomBorderColor, height: 1.0),
      ),
      actions: [
        Padding(
          padding: EdgeInsets.only(left: 4.0, right: isWide ? 4.0 : 0.0),
          child: VehicleSwitcherPill(
            vehicleName: currentVehicle?.displayName ?? 'Select vehicle',
            isWide: isWide,
            onPressed: () => showVehicleSwitcher(context),
          ),
        ),
        Padding(
          padding: EdgeInsets.only(right: isWide ? 8.0 : 4.0),
          child: Semantics(
            label: notificationsSemantics,
            button: true,
            child: IconButton(
              tooltip: 'Notifications',
              icon: Badge(
                isLabelVisible: badgeLabel.isNotEmpty,
                label: Text(badgeLabel),
                backgroundColor: isNotificationsActive
                    ? AppTheme.accentColor
                    : null,
                child: Icon(
                  isNotificationsActive
                      ? Icons.notifications_rounded
                      : Icons.notifications_outlined,
                  color: isNotificationsActive ? AppTheme.accentColor : null,
                ),
              ),
              onPressed: onNotificationTap,
            ),
          ),
        ),
      ],
    );
  }
}
