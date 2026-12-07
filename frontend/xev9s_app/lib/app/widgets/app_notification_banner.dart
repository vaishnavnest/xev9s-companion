import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';

/// Displays a floating, auto-dismissing notification banner via [messenger]
/// with an optional action button and a manual close ("X") button.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason>
showAppNotificationBanner({
  required ScaffoldMessengerState messenger,
  required String title,
  String? message,
  IconData icon = Icons.notifications_rounded,
  Color? accentColor,
  String actionLabel = 'View',
  VoidCallback? onAction,
  Duration duration = const Duration(seconds: 4),
}) {
  messenger.hideCurrentSnackBar();
  late final ScaffoldFeatureController<SnackBar, SnackBarClosedReason>
      controller;
  controller = messenger.showSnackBar(
    SnackBar(
      duration: duration,
      behavior: SnackBarBehavior.floating,
      backgroundColor: Colors.transparent,
      elevation: 0,
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      dismissDirection: DismissDirection.horizontal,
      content: AppNotificationBanner(
        title: title,
        message: message,
        icon: icon,
        accentColor: accentColor,
        actionLabel: actionLabel,
        duration: duration,
        onAction: onAction == null
            ? null
            : () {
                controller.close();
                onAction();
              },
        onDismiss: () => controller.close(),
      ),
    ),
  );
  return controller;
}

/// Floating notification banner card with leading icon badge, title/message
/// hierarchy, optional action pill, manual close button, and guaranteed
/// auto-dismiss timer (even when `accessibleNavigation` is enabled).
class AppNotificationBanner extends StatefulWidget {
  const AppNotificationBanner({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.notifications_rounded,
    this.accentColor,
    this.actionLabel = 'View',
    this.onAction,
    required this.onDismiss,
    this.duration = const Duration(seconds: 4),
  });

  final String title;
  final String? message;
  final IconData icon;
  final Color? accentColor;
  final String actionLabel;
  final VoidCallback? onAction;
  final VoidCallback onDismiss;
  final Duration duration;

  @override
  State<AppNotificationBanner> createState() => _AppNotificationBannerState();
}

class _AppNotificationBannerState extends State<AppNotificationBanner> {
  Timer? _autoDismissTimer;

  @override
  void initState() {
    super.initState();
    _autoDismissTimer = Timer(widget.duration, () {
      if (mounted) {
        widget.onDismiss();
      }
    });
  }

  @override
  void dispose() {
    _autoDismissTimer?.cancel();
    super.dispose();
  }

  void _handleDismiss() {
    _autoDismissTimer?.cancel();
    widget.onDismiss();
  }

  void _handleAction() {
    _autoDismissTimer?.cancel();
    widget.onAction?.call();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final accent = widget.accentColor ?? AppTheme.accentColor;
    final surfaceBg =
        isDark ? const Color(0xFF102830) : const Color(0xFF0E2228);
    final hasMessage =
        widget.message != null && widget.message!.trim().isNotEmpty;

    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        decoration: BoxDecoration(
          color: surfaceBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: accent.withValues(alpha: 0.32),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.38 : 0.18),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(widget.icon, color: accent, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.title,
                    maxLines: hasMessage ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFFF3FAFA),
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      height: 1.25,
                    ),
                  ),
                  if (hasMessage) ...[
                    const SizedBox(height: 2),
                    Text(
                      widget.message!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Color(0xFFB4CBD0),
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        height: 1.3,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (widget.onAction != null) ...[
              const SizedBox(width: 8),
              Material(
                color: accent.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(8),
                child: InkWell(
                  onTap: _handleAction,
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    child: Text(
                      widget.actionLabel,
                      style: TextStyle(
                        color: accent,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
            const SizedBox(width: 2),
            IconButton(
              onPressed: _handleDismiss,
              tooltip: 'Dismiss',
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.all(6),
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: Color(0xFF9CB5BA),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
