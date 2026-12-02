import 'package:equatable/equatable.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_saver_service.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/error_codes.dart';
import '../../auth/application/auth_controller.dart';
import '../../vehicles/selected_vehicle_provider.dart';
import '../data/report_repository.dart';
import '../domain/report.dart';
import 'reports_notifier.dart';

/// Per-report download lifecycle status.
enum ReportDownloadPhase { idle, downloading, saved, failed }

/// State for a single report download.
class ReportDownloadState extends Equatable {
  const ReportDownloadState({
    this.phase = ReportDownloadPhase.idle,
    this.fileName,
    this.savedLocation,
    this.errorMessage,
  });

  const ReportDownloadState.idle() : this(phase: ReportDownloadPhase.idle);

  final ReportDownloadPhase phase;
  final String? fileName;
  final String? savedLocation;
  final String? errorMessage;

  bool get isDownloading => phase == ReportDownloadPhase.downloading;

  @override
  List<Object?> get props => [phase, fileName, savedLocation, errorMessage];
}

/// Manages per-report binary downloads and delegates saving to [FileSaverService].
class ReportDownloadController
    extends Notifier<Map<String, ReportDownloadState>> {
  @override
  Map<String, ReportDownloadState> build() {
    ref.watch(authControllerProvider);
    ref.watch(selectedVehicleProvider);
    return const {};
  }

  ReportDownloadState stateFor(String reportId) =>
      state[reportId] ?? const ReportDownloadState.idle();

  Future<void> download(String reportId, {Report? reportHint}) async {
    if (stateFor(reportId).isDownloading) return;

    _setReportState(
      reportId,
      const ReportDownloadState(phase: ReportDownloadPhase.downloading),
    );

    try {
      final repo = ref.read(reportRepositoryProvider);
      final saver = ref.read(fileSaverServiceProvider);
      final downloaded = await repo.download(reportId, reportHint: reportHint);
      final savedLocation = await saver.save(
        bytes: downloaded.bytes,
        fileName: downloaded.fileName,
        mimeType: downloaded.mimeType,
      );

      _setReportState(
        reportId,
        ReportDownloadState(
          phase: ReportDownloadPhase.saved,
          fileName: downloaded.fileName,
          savedLocation: savedLocation.isNotEmpty ? savedLocation : null,
        ),
      );
    } on AppError catch (error) {
      if (error.code == ApiErrorCode.reportNotReady ||
          error.httpStatus == 409) {
        await ref.read(reportsProvider.notifier).refreshReport(reportId);
        _setReportState(
          reportId,
          const ReportDownloadState(
            phase: ReportDownloadPhase.failed,
            errorMessage: "This report isn't ready yet.",
          ),
        );
        return;
      }
      _setReportState(
        reportId,
        ReportDownloadState(
          phase: ReportDownloadPhase.failed,
          errorMessage: error.displayMessage,
        ),
      );
    } catch (error) {
      _setReportState(
        reportId,
        const ReportDownloadState(
          phase: ReportDownloadPhase.failed,
          errorMessage: 'Failed to download report. Please try again.',
        ),
      );
    }
  }

  void _setReportState(String reportId, ReportDownloadState next) {
    state = {...state, reportId: next};
  }
}

final reportDownloadControllerProvider =
    NotifierProvider<
      ReportDownloadController,
      Map<String, ReportDownloadState>
    >(ReportDownloadController.new);
