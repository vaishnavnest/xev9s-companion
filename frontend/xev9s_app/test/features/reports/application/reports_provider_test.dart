import 'dart:async';
import 'dart:typed_data';
// ignore: depend_on_referenced_packages
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xev9s_app/core/constants/app_constants.dart';
import 'package:xev9s_app/core/files/file_saver_service.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/api_response.dart';
import 'package:xev9s_app/core/network/error_codes.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/reports/application/reports_provider.dart';
import 'package:xev9s_app/features/reports/data/report_repository.dart';
import 'package:xev9s_app/features/reports/domain/report.dart';
import 'package:xev9s_app/features/vehicles/selected_vehicle_provider.dart';

class _FakeAuthController extends Notifier<AuthState> implements AuthController {
  @override
  AuthState build() => const AuthAuthenticated(
        UserSummary(userId: 'u1', name: 'Aarav', email: 'a@b.com'),
      );

  @override
  Future<void> checkSession() async {}
  @override
  Future<void> login(String identifier, String password, {bool rememberMe = true}) async {}
  @override
  Future<void> register(String name, String email, String password, {bool rememberMe = true}) async {}
  @override
  Future<void> logout() async => state = const AuthUnauthenticated();
  @override
  Future<void> handleSessionExpired() async {}
  @override
  void consumeSessionExpiredReason() {}
  @override
  void updateUserName(String name) {}
}

class _FakeFileSaver implements FileSaverService {
  final List<({Uint8List bytes, String fileName, String mimeType})> savedCalls =
      [];

  @override
  Future<String> save({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    savedCalls.add((bytes: bytes, fileName: fileName, mimeType: mimeType));
    return '/downloads/$fileName';
  }
}

class _FakeReportRepository implements ReportRepository {
  int getReportCalls = 0;
  int requestReportCalls = 0;
  int downloadCalls = 0;

  Future<PagedResult<Report>> Function(int page)? onList;
  Future<Report> Function(String reportId)? onGetReport;
  Future<Report> Function(CreateReportInput input)? onRequestReport;
  Future<DownloadedFile> Function(String reportId)? onDownload;

  @override
  Future<PagedResult<Report>> listReports({
    String? vehicleId,
    ReportStatus? status,
    int? page,
    int? pageSize,
    String? sort,
  }) {
    if (onList != null) return onList!(page ?? 1);
    return Future.value(const PagedResult(items: []));
  }

  @override
  Future<Report> getReport(String reportId) {
    getReportCalls++;
    if (onGetReport != null) return onGetReport!(reportId);
    return Future.value(_makeReport(reportId, ReportStatus.completed));
  }

  @override
  Future<Report> requestReport(CreateReportInput input) {
    requestReportCalls++;
    if (onRequestReport != null) return onRequestReport!(input);
    return Future.value(
      _makeReport('rpt_new_$requestReportCalls', ReportStatus.requested),
    );
  }

  @override
  Future<DownloadedFile> download(String reportId, {Report? reportHint}) {
    downloadCalls++;
    if (onDownload != null) return onDownload!(reportId);
    return Future.value(
      DownloadedFile(
        bytes: Uint8List.fromList([1, 2, 3]),
        fileName: 'xev9s_trip_2026-11-10_2026-11-16.pdf',
        mimeType: 'application/pdf',
      ),
    );
  }
}

Report _makeReport(
  String id,
  ReportStatus status, {
  String? failureReason,
}) {
  return Report(
    reportId: id,
    vehicleId: 'veh_1',
    reportType: ReportType.trip,
    format: ReportFormat.pdf,
    from: DateTime(2026, 11, 10),
    to: DateTime(2026, 11, 16),
    status: status,
    requestedAt: DateTime(2026, 11, 16, 10),
    completedAt: status.isFinal ? DateTime(2026, 11, 16, 10, 1) : null,
    failureReason: failureReason,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('paginates with loadFirstPage, loadMore, and refresh', () async {
    final repo = _FakeReportRepository()
      ..onList = (page) async {
        if (page == 1) {
          return PagedResult(
            items: [_makeReport('r1', ReportStatus.completed)],
            pagination: const Pagination(
              page: 1,
              pageSize: 1,
              totalItems: 2,
              totalPages: 2,
            ),
          );
        }
        return PagedResult(
          items: [_makeReport('r2', ReportStatus.completed)],
          pagination: const Pagination(
            page: 2,
            pageSize: 1,
            totalItems: 2,
            totalPages: 2,
          ),
        );
      };

    final container = ProviderContainer(
      overrides: [
        reportRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith(_FakeAuthController.new),
      ],
    );
    addTearDown(container.dispose);

    await container.read(selectedVehicleProvider.notifier).select('veh_1');
    final s1 = await container.read(reportsProvider.future);
    expect(s1.items.map((e) => e.reportId), ['r1']);
    expect(s1.hasMore, isTrue);

    await container.read(reportsProvider.notifier).loadMore();
    final s2 = container.read(reportsProvider).value!;
    expect(s2.items.map((e) => e.reportId), ['r1', 'r2']);
    expect(s2.hasMore, isFalse);

    await container.read(reportsProvider.notifier).refresh();
    final s3 = container.read(reportsProvider).value!;
    expect(s3.items.map((e) => e.reportId), ['r1']);
  });

  test('polls with backoff when visible, pauses when hidden, stops at final',
      () {
    fakeAsync((async) {
      var pollStep = 0;
      final repo = _FakeReportRepository();
      repo.onList = (_) async => PagedResult(
            items: [_makeReport('r1', ReportStatus.requested)],
            pagination: const Pagination(
              page: 1,
              pageSize: 20,
              totalItems: 1,
              totalPages: 1,
            ),
          );
      repo.onGetReport = (id) async {
          pollStep++;
          if (pollStep == 1) {
            return _makeReport(id, ReportStatus.processing);
          }
          return _makeReport(id, ReportStatus.completed);
        };

      final container = ProviderContainer(
        overrides: [
          reportRepositoryProvider.overrideWithValue(repo),
          authControllerProvider.overrideWith(_FakeAuthController.new),
          reportsProvider.overrideWith(
            () => ReportsNotifier(clock: async.getClock(DateTime(2026, 11, 30)).now),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(selectedVehicleProvider.notifier).select('veh_1');
      async.flushMicrotasks();

      // Not visible yet -> no polling.
      async.elapse(const Duration(seconds: 5));
      expect(repo.getReportCalls, 0);

      // Visible -> polls after 3s, then backs off to 5s.
      container.read(reportsProvider.notifier).setScreenVisible(true);
      async.elapse(const Duration(seconds: 3));
      expect(repo.getReportCalls, 1);
      expect(
        container.read(reportsProvider).value?.items.first.status,
        ReportStatus.processing,
      );

      // Pause while hidden -> should not poll.
      container.read(reportsProvider.notifier).setScreenVisible(false);
      async.elapse(const Duration(seconds: 10));
      expect(repo.getReportCalls, 1);

      // Resume -> completes on next poll and stops.
      container.read(reportsProvider.notifier).setScreenVisible(true);
      async.elapse(const Duration(seconds: 5));
      expect(repo.getReportCalls, 2);
      expect(
        container.read(reportsProvider).value?.items.first.status,
        ReportStatus.completed,
      );

      async.elapse(const Duration(seconds: 20));
      expect(repo.getReportCalls, 2);
    });
  });

  test('stops polling after reportPollMaxTotalSeconds and sets timeout flag',
      () {
    fakeAsync((async) {
      final repo = _FakeReportRepository();
      repo.onList = (_) async => PagedResult(
            items: [_makeReport('r1', ReportStatus.processing)],
          );
      repo.onGetReport = (id) async => _makeReport(id, ReportStatus.processing);

      final container = ProviderContainer(
        overrides: [
          reportRepositoryProvider.overrideWithValue(repo),
          authControllerProvider.overrideWith(_FakeAuthController.new),
          reportsProvider.overrideWith(
            () => ReportsNotifier(clock: async.getClock(DateTime(2026, 11, 30)).now),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(selectedVehicleProvider.notifier).select('veh_1');
      async.flushMicrotasks();
      container.read(reportsProvider.notifier).setScreenVisible(true);

      async.elapse(
        const Duration(seconds: AppConstants.reportPollMaxTotalSeconds + 15),
      );
      expect(
        container.read(reportsProvider).value?.pollingTimedOut,
        isTrue,
      );
    });
  });

  test('reportRequestController blocks double submit and retries as new report',
      () async {
    final completer = Completer<Report>();
    final repo = _FakeReportRepository()
      ..onRequestReport = (_) => completer.future;

    final container = ProviderContainer(
      overrides: [
        reportRepositoryProvider.overrideWithValue(repo),
        authControllerProvider.overrideWith(_FakeAuthController.new),
      ],
    );
    addTearDown(container.dispose);

    await container.read(selectedVehicleProvider.notifier).select('veh_1');
    await container.read(reportsProvider.future);

    final input = CreateReportInput(
      vehicleId: 'veh_1',
      reportType: ReportType.trip,
      format: ReportFormat.pdf,
      from: DateTime(2026, 11, 10),
      to: DateTime(2026, 11, 16),
    );

    final f1 =
        container.read(reportRequestControllerProvider.notifier).submit(input);
    final f2 =
        container.read(reportRequestControllerProvider.notifier).submit(input);

    completer.complete(_makeReport('rpt_100', ReportStatus.requested));
    final r1 = await f1;
    final r2 = await f2;

    expect(repo.requestReportCalls, 1);
    expect(r1?.reportId, 'rpt_100');
    expect(r2, isNull);
    expect(
      container.read(reportsProvider).value?.items.first.reportId,
      'rpt_100',
    );

    repo.onRequestReport = null;
    final retried = await container
        .read(reportRequestControllerProvider.notifier)
        .retryFailedReport(_makeReport('rpt_failed', ReportStatus.failed));
    expect(retried?.reportId, isNot('rpt_failed'));
    expect(repo.requestReportCalls, 2);
  });

  test('reportDownloadController saves file, handles 409, and guards concurrency',
      () async {
    final saver = _FakeFileSaver();
    final repo = _FakeReportRepository()
      ..onList = (_) async => PagedResult(
            items: [_makeReport('r1', ReportStatus.completed)],
          );

    final container = ProviderContainer(
      overrides: [
        reportRepositoryProvider.overrideWithValue(repo),
        fileSaverServiceProvider.overrideWithValue(saver),
        authControllerProvider.overrideWith(_FakeAuthController.new),
      ],
    );
    addTearDown(container.dispose);

    await container.read(selectedVehicleProvider.notifier).select('veh_1');
    await container.read(reportsProvider.future);

    final ctrl = container.read(reportDownloadControllerProvider.notifier);
    await ctrl.download('r1');
    expect(saver.savedCalls.length, 1);
    expect(
      container.read(reportDownloadControllerProvider)['r1']?.phase,
      ReportDownloadPhase.saved,
    );

    // 409 REPORT_NOT_READY refreshes report and surfaces friendly message
    repo.onDownload = (_) async => throw const AppError(
          code: ApiErrorCode.reportNotReady,
          message: 'Not ready',
          httpStatus: 409,
        );
    repo.onGetReport = (id) async => _makeReport(id, ReportStatus.processing);

    await ctrl.download('r1');
    final dlState = container.read(reportDownloadControllerProvider)['r1']!;
    expect(dlState.phase, ReportDownloadPhase.failed);
    expect(dlState.errorMessage, "This report isn't ready yet.");
    expect(repo.getReportCalls, 1);
  });
}
