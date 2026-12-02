import 'package:material_ui/material_ui.dart';

import '../../../../core/utils/formatters.dart';
import '../../../../core/utils/unit_formatter.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../domain/trip_detail.dart';
import '../trips_view_model.dart';

/// Summary card showing trip metadata, timing, distance, speed, battery, and
/// energy consumption.
class TripDetailSummaryCard extends StatelessWidget {
  const TripDetailSummaryCard({
    super.key,
    required this.detail,
    required this.formatter,
  });

  final TripDetail detail;
  final UnitFormatter formatter;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      key: const Key('trip_summary_card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Trip Summary',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const Spacer(),
                StatusChip(
                  label: detail.isOngoing ? 'Ongoing' : 'Completed',
                  type: detail.isOngoing
                      ? ChipStatusType.warning
                      : ChipStatusType.success,
                  icon: detail.isOngoing
                      ? Icons.directions_car_rounded
                      : Icons.check_circle_outline_rounded,
                ),
              ],
            ),
            const Divider(height: 24),
            _SummaryRow(
              label: 'Start location',
              value: TripsViewModel.locationLabel(detail.startLocation),
            ),
            _SummaryRow(
              label: 'End location',
              value: detail.endLocation == null
                  ? Formatters.nullPlaceholder
                  : TripsViewModel.locationLabel(detail.endLocation),
            ),
            _SummaryRow(
              label: 'Started',
              value: TripsViewModel.startedAtLabel(detail.startedAt),
            ),
            _SummaryRow(
              label: 'Ended',
              value: TripsViewModel.endedAtLabel(detail),
            ),
            _SummaryRow(
              label: 'Duration',
              value: TripsViewModel.detailDurationLabel(detail),
            ),
            _SummaryRow(
              label: 'Distance',
              value: detail.isOngoing
                  ? Formatters.nullPlaceholder
                  : TripsViewModel.distanceLabel(
                      detail.distanceKm,
                      formatter: formatter,
                    ),
            ),
            _SummaryRow(
              label: 'Average speed',
              value: TripsViewModel.averageSpeedLabel(
                detail.averageSpeedKmh,
                formatter: formatter,
              ),
            ),
            _SummaryRow(
              label: 'Battery',
              value: TripsViewModel.batteryRangeLabel(detail),
            ),
            _SummaryRow(
              label: 'Energy used',
              value: detail.isOngoing
                  ? Formatters.nullPlaceholder
                  : TripsViewModel.energyLabel(detail.energyConsumedKwh),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
