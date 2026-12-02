import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_controller.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../data/report_repository.dart';
import '../domain/report.dart';
import 'reports_notifier.dart';

/// State for [ReportRequestController].
class ReportRequestState extends Equatable {
  const ReportRequestState({
    this.isSubmitting = false,
    this.error,
    this.lastSubmitted,
  });

  final bool isSubmitting;
  final Object? error;
  final Report? lastSubmitted;

  @override
  List<Object?> get props => [isSubmitting, error, lastSubmitted];
}

/// Handles report creation requests and prevents double submissions.
class ReportRequestController extends Notifier<ReportRequestState> {
  @override
  ReportRequestState build() {
    ref.watch(authControllerProvider);
    ref.watch(selectedVehicleProvider);
    return const ReportRequestState();
  }

  Future<Report?> submit(CreateReportInput input) async {
    if (state.isSubmitting) return null;
    state = const ReportRequestState(isSubmitting: true);
    try {
      final repo = ref.read(reportRepositoryProvider);
      final created = await repo.requestReport(input);
      ref.read(reportsProvider.notifier).addRequestedReport(created);
      state = ReportRequestState(isSubmitting: false, lastSubmitted: created);
      return created;
    } catch (error) {
      state = ReportRequestState(isSubmitting: false, error: error);
      return null;
    }
  }

  /// Retrying a failed report always creates a NEW report request.
  Future<Report?> retryFailedReport(Report failedReport) {
    return submit(
      CreateReportInput(
        vehicleId: failedReport.vehicleId,
        reportType: failedReport.reportType,
        format: failedReport.format,
        from: failedReport.from,
        to: failedReport.to,
      ),
    );
  }

  void clearError() {
    if (state.error != null) {
      state = ReportRequestState(
        isSubmitting: state.isSubmitting,
        lastSubmitted: state.lastSubmitted,
      );
    }
  }
}

final reportRequestControllerProvider =
    NotifierProvider<ReportRequestController, ReportRequestState>(
      ReportRequestController.new,
    );
