import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/network/api_exception.dart';
import '../../../../core/network/error_codes.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/error_view.dart';
import '../../../../shared/widgets/loading_view.dart';
import 'providers/charging_session_detail_provider.dart';
import 'widgets/charging_session_banners.dart';
import 'widgets/charging_session_detail_card.dart';

/// Charging session detail page (/charging/sessions/:sessionId)
class ChargingSessionDetailPage extends ConsumerWidget {
  const ChargingSessionDetailPage({super.key, required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(chargingSessionDetailProvider(sessionId));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Session Details'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/charging/sessions'),
        ),
      ),
      body: detailAsync.when(
        loading: () => const LoadingView(message: 'Loading session details...'),
        error: (error, _) {
          final is404 =
              error is AppError &&
              (error.code == ApiErrorCode.notFound ||
                  error.code == ApiErrorCode.vehicleNotFound);

          if (is404) {
            return Center(
              child: EmptyState(
                key: const Key('session_not_found'),
                title: 'Session not found',
                message: 'The requested charging session could not be located.',
                actionLabel: 'Back to sessions',
                onAction: () => context.go('/charging/sessions'),
              ),
            );
          }

          final appError = error is AppError
              ? error
              : AppError.unknown(error.toString());
          return ErrorView(
            error: appError,
            message: appError.displayMessage,
            onRetry: () =>
                ref.invalidate(chargingSessionDetailProvider(sessionId)),
          );
        },
        data: (session) => SingleChildScrollView(
          padding: const EdgeInsets.all(16.0),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (session.isActive) ...[
                    const ChargingSessionInProgressBanner(),
                    const SizedBox(height: 16),
                  ],
                  if (session.isInterrupted) ...[
                    ChargingSessionInterruptedBanner(
                      reason: session.interruptionReason,
                    ),
                    const SizedBox(height: 16),
                  ],
                  ChargingSessionDetailCard(session: session),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
