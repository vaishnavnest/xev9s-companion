import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../application/command_session.dart';
import 'active_command_finished_view.dart';
import 'active_command_status_views.dart';
import 'active_command_tracking_view.dart';

/// Card showing the current in-flight or recently completed command status (UC-05).
class ActiveCommandCard extends StatefulWidget {
  const ActiveCommandCard({
    super.key,
    required this.session,
    required this.vehicleId,
    required this.onRetry,
    required this.onConfirmRetry,
    required this.onDismiss,
    required this.onManualPoll,
    required this.onRetryStatusRefresh,
  });

  final CommandSession session;
  final String vehicleId;
  final VoidCallback onRetry;
  final VoidCallback onConfirmRetry;
  final VoidCallback onDismiss;
  final VoidCallback onManualPoll;
  final VoidCallback onRetryStatusRefresh;

  @override
  State<ActiveCommandCard> createState() => _ActiveCommandCardState();
}

class _ActiveCommandCardState extends State<ActiveCommandCard> {
  Timer? _ticker;
  int _elapsedSeconds = 0;

  @override
  void initState() {
    super.initState();
    _startOrUpdateTicker();
  }

  @override
  void didUpdateWidget(ActiveCommandCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.session.phase != oldWidget.session.phase ||
        widget.session.startedAt != oldWidget.session.startedAt) {
      _startOrUpdateTicker();
    }
  }

  void _startOrUpdateTicker() {
    _ticker?.cancel();
    if (widget.session.phase == CommandPhase.tracking ||
        widget.session.phase == CommandPhase.submitting) {
      final started = widget.session.startedAt ?? DateTime.now();
      _elapsedSeconds = DateTime.now().difference(started).inSeconds;
      _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {
          _elapsedSeconds = DateTime.now().difference(started).inSeconds;
        });
      });
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    if (session.phase == CommandPhase.idle) {
      return const SizedBox.shrink();
    }

    return Card(
      elevation: 2,
      margin: const EdgeInsets.symmetric(vertical: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: switch (session.phase) {
          CommandPhase.submitting => ActiveCommandSubmittingView(
            session: session,
          ),
          CommandPhase.tracking => ActiveCommandTrackingView(
            session: session,
            elapsedSeconds: _elapsedSeconds,
            onManualPoll: widget.onManualPoll,
          ),
          CommandPhase.submitUnconfirmed => ActiveCommandUnconfirmedView(
            onConfirmRetry: widget.onConfirmRetry,
          ),
          CommandPhase.finished => ActiveCommandFinishedView(
            session: session,
            onRetry: widget.onRetry,
            onDismiss: widget.onDismiss,
            onRetryStatusRefresh: widget.onRetryStatusRefresh,
          ),
          CommandPhase.idle => const SizedBox.shrink(),
        },
      ),
    );
  }
}
