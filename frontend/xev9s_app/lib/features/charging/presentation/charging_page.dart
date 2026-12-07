import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../shared/widgets/async_value_view.dart';
import '../../../../shared/widgets/stale_banner.dart';
import '../../vehicles/domain/vehicle_status.dart';
import 'providers/charging_overview_provider.dart';
import 'providers/charging_view_provider.dart';
import 'widgets/charging_action_cards.dart';
import 'widgets/charging_status_battery_card.dart';

/// Charging overview screen (UC-04) customized to match the design specifications
/// with a 10-segment capsule battery indicator, rounded mint cards, and teal pill buttons.
/// Fully adaptive to both Light and Dark theme modes.
class ChargingPage extends ConsumerStatefulWidget {
  const ChargingPage({super.key});

  @override
  ConsumerState<ChargingPage> createState() => _ChargingPageState();
}

class _ChargingPageState extends ConsumerState<ChargingPage> {
  Timer? _ticker;
  int? _tickingDurationSeconds;
  int? _serverDurationBase;
  ChargingState? _lastState;
  bool _wasActivelyCharging = false;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  void _syncDurationTimer(ChargingViewState? data) {
    if (data == null) {
      _ticker?.cancel();
      _tickingDurationSeconds = null;
      _serverDurationBase = null;
      _lastState = null;
      _wasActivelyCharging = false;
      return;
    }

    final isActivelyCharging =
        data.state == ChargingState.charging &&
        (data.powerKw == null || data.powerKw! > 0);
    final serverDuration = data.sessionDurationSeconds;

    if (serverDuration != _serverDurationBase ||
        data.state != _lastState ||
        isActivelyCharging != _wasActivelyCharging) {
      _serverDurationBase = serverDuration;
      _tickingDurationSeconds =
          serverDuration ?? (isActivelyCharging ? 0 : null);
      _lastState = data.state;
      _wasActivelyCharging = isActivelyCharging;

      _ticker?.cancel();
      if (isActivelyCharging) {
        _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
          if (mounted) {
            setState(() {
              _tickingDurationSeconds = (_tickingDurationSeconds ?? 0) + 1;
            });
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final viewAsync = ref.watch(chargingViewProvider);

    viewAsync.whenData(_syncDurationTimer);

    final scaffoldBg = isDark
        ? theme.scaffoldBackgroundColor
        : const Color(0xFFEEF5F4);

    return Scaffold(
      backgroundColor: scaffoldBg,
      body: AsyncValueView<ChargingViewState?>(
        value: viewAsync,
        onRetry: () => ref.read(chargingOverviewProvider.notifier).refresh(),
        data: (data) {
          if (data == null) {
            return const Center(child: Text('No vehicle selected'));
          }
          return _buildContent(context, data);
        },
      ),
    );
  }

  Widget _buildContent(BuildContext context, ChargingViewState data) {
    final isDesktop = MediaQuery.of(context).size.width >= 720;
    final displayDuration = data.state == ChargingState.charging
        ? (_tickingDurationSeconds ?? data.sessionDurationSeconds)
        : data.sessionDurationSeconds;

    return RefreshIndicator(
      onRefresh: () => ref.read(chargingOverviewProvider.notifier).refresh(),
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 16.0),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (data.isOffline) ...[
                  StaleBanner(
                    lastUpdatedAt: data.lastUpdatedAt,
                    message: 'Vehicle is offline. Live charging telemetry may be outdated.',
                  ),
                  const SizedBox(height: 12),
                ],
                if (isDesktop)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          children: [
                            ChargingStatusBatteryCard(
                              data: data,
                              displayDuration: displayDuration,
                            ),
                            const SizedBox(height: 16),
                            const ChargingHistoryCard(),
                          ],
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          children: [
                            ChargingTargetCard(data: data),
                            const SizedBox(height: 16),
                            ChargingScheduleCard(data: data),
                          ],
                        ),
                      ),
                    ],
                  )
                else ...[
                  ChargingStatusBatteryCard(
                    data: data,
                    displayDuration: displayDuration,
                  ),
                  const SizedBox(height: 16),
                  ChargingTargetCard(data: data),
                  const SizedBox(height: 16),
                  ChargingScheduleCard(data: data),
                  const SizedBox(height: 16),
                  const ChargingHistoryCard(),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
