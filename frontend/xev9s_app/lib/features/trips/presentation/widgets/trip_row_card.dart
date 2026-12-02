import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/unit_formatter.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../domain/trip.dart';
import '../trips_view_model.dart';

/// Card representing a single trip entry in the paginated trips history list.
class TripRowCard extends ConsumerWidget {
  const TripRowCard({super.key, required this.trip, required this.onTap});

  final Trip trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final formatter = ref.watch(unitFormatterProvider);
    final isOngoing = trip.isOngoing;
    final routeText = TripsViewModel.routeLabel(trip);
    final timeRangeText = TripsViewModel.timeRangeLabel(trip);
    final distanceText = TripsViewModel.distanceLabel(
      trip.distanceKm,
      formatter: formatter,
    );
    final durationText = TripsViewModel.rowDurationLabel(trip);
    final energyText = TripsViewModel.energyLabel(trip.energyConsumedKwh);

    return Semantics(
      button: true,
      label: 'Trip $routeText, $timeRangeText, $distanceText',
      child: Card(
        key: Key('trip_row_${trip.tripId}'),
        elevation: isOngoing ? 2 : 0,
        color: isOngoing
            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.35)
            : theme.colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: isOngoing
                ? theme.colorScheme.primary
                : theme.colorScheme.outlineVariant,
            width: isOngoing ? 1.5 : 1.0,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 72),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          timeRangeText,
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: isOngoing
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                      if (isOngoing) ...[
                        Container(
                          key: Key('trip_in_progress_badge_${trip.tripId}'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          margin: const EdgeInsets.only(right: 6),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            TripsViewModel.inProgressLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.onPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      StatusChip(
                        label: isOngoing ? 'Ongoing' : 'Completed',
                        type: isOngoing
                            ? ChipStatusType.warning
                            : ChipStatusType.success,
                        icon: isOngoing
                            ? Icons.directions_car_rounded
                            : Icons.check_circle_outline_rounded,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    routeText,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 16,
                    runSpacing: 6,
                    children: [
                      _MetricPill(
                        icon: Icons.straighten_rounded,
                        label: distanceText,
                      ),
                      _MetricPill(
                        icon: Icons.timer_outlined,
                        label: durationText,
                      ),
                      _MetricPill(icon: Icons.bolt_rounded, label: energyText),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MetricPill extends StatelessWidget {
  const _MetricPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
        ),
      ],
    );
  }
}
