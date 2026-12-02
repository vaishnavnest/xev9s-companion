import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/unit_formatter.dart';
import '../../domain/trip_detail.dart';
import '../trips_view_model.dart';

/// Live-updating banner displayed at the top of [TripDetailPage] while a trip
/// is currently ongoing.
class TripDetailOngoingBanner extends StatelessWidget {
  const TripDetailOngoingBanner({
    super.key,
    required this.detail,
    required this.now,
    required this.formatter,
  });

  final TripDetail detail;
  final DateTime now;
  final UnitFormatter formatter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final elapsedText = TripsViewModel.liveElapsedLabel(detail.elapsedAt(now));

    return Container(
      key: const Key('trip_ongoing_banner'),
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.primaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.primary),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.directions_car_rounded,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Text(
                'Trip in progress',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 20,
            runSpacing: 6,
            children: [
              Text(
                'So far: $elapsedText',
                key: const Key('trip_ongoing_elapsed'),
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              if (detail.distanceKm != null)
                Text(
                  'Distance so far: ${TripsViewModel.distanceLabel(detail.distanceKm, formatter: formatter)}',
                  style: theme.textTheme.bodyMedium,
                ),
            ],
          ),
        ],
      ),
    );
  }
}
