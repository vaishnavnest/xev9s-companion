import 'package:material_ui/material_ui.dart';

/// Banner shown at the top of [ChargingSessionDetailPage] for active sessions.
class ChargingSessionInProgressBanner extends StatelessWidget {
  const ChargingSessionInProgressBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('in_progress_banner'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.bolt, color: Colors.blue.shade800),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'This charging session is currently in progress.',
              style: TextStyle(
                color: Colors.blue.shade900,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Banner highlighting why a charging session was interrupted.
class ChargingSessionInterruptedBanner extends StatelessWidget {
  const ChargingSessionInterruptedBanner({super.key, this.reason});

  final String? reason;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('interrupted_banner'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.red.shade800),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Charging Interrupted',
                  style: TextStyle(
                    color: Colors.red.shade900,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  reason ??
                      'Session was prematurely disconnected or power was lost.',
                  style: TextStyle(color: Colors.red.shade900, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
