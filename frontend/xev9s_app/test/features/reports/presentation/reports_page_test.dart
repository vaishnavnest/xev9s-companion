import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xev9s_app/core/files/file_saver_service.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/api_response.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/reports/data/report_repository.dart';
import 'package:xev9s_app/features/reports/domain/report.dart';
import 'package:xev9s_app/features/reports/presentation/reports_page.dart';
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

class _FixedVehicleNotifier extends SelectedVehicleNotifier {
  @override
  String? build() => 'veh_1';
}

class _FakeFileSaver implements FileSaverService {
  int calls = 0;

  @override
  Future<String> save({
    required Uint8List bytes,
    required String fileName,
    required String mimeType,
  }) async {
    calls++;
    return '';
  }
}

class _FakeReportRepo implements ReportRepository {
  List<Report> items = [];
  int requestCalls = 0;

  @override
  Future<PagedResult<Report>> listReports({
    String? vehicleId,
    ReportStatus? status,
    int? page,
    int? pageSize,
    String? sort,
  }) async {
    return PagedResult(
      items: items,
      pagination: Pagination(
        page: page ?? 1,
        pageSize: 20,
        totalItems: items.length,
        totalPages: 1,
      ),
    );
  }

  @override
  Future<Report> getReport(String reportId) async =>
      items.firstWhere((e) => e.reportId == reportId);

  @override
  Future<Report> requestReport(CreateReportInput input) async {
    requestCalls++;
    return Report(
      reportId: 'rpt_retry_$requestCalls',
      vehicleId: input.vehicleId,
      reportType: input.reportType,
      format: input.format,
      from: input.from,
      to: input.to,
      status: ReportStatus.requested,
      requestedAt: DateTime(2026, 11, 30, 12),
    );
  }

  @override
  Future<DownloadedFile> download(String reportId, {Report? reportHint}) async {
    return DownloadedFile(
      bytes: Uint8List.fromList([1, 2, 3]),
      fileName: 'xev9s_trip_2026-11-10_2026-11-16.pdf',
      mimeType: 'application/pdf',
    );
  }
}

Report _report(
  String id,
  ReportStatus status, {
  String? reason,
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
    completedAt: status.isFinal ? DateTime(2026, 11, 16, 10, 5) : null,
    failureReason: reason,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows empty state when no reports exist', (tester) async {
    final repo = _FakeReportRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reportRepositoryProvider.overrideWithValue(repo),
          authControllerProvider.overrideWith(_FakeAuthController.new),
          selectedVehicleProvider.overrideWith(_FixedVehicleNotifier.new),
        ],
        child: const MaterialApp(home: ReportsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('No reports yet'), findsOneWidget);
    expect(find.text('Generate report'), findsOneWidget);
  });

  testWidgets('renders statuses, downloads completed report, and retries failed with confirmation',
      (tester) async {
    final saver = _FakeFileSaver();
    final repo = _FakeReportRepo()
      ..items = [
        _report('r_proc', ReportStatus.processing),
        _report('r_done', ReportStatus.completed),
        _report('r_fail', ReportStatus.failed, reason: 'No data available'),
      ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reportRepositoryProvider.overrideWithValue(repo),
          fileSaverServiceProvider.overrideWithValue(saver),
          authControllerProvider.overrideWith(_FakeAuthController.new),
          selectedVehicleProvider.overrideWith(_FixedVehicleNotifier.new),
        ],
        child: const MaterialApp(home: ReportsPage()),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Processing'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Failed'), findsOneWidget);
    expect(find.text('No data available'), findsOneWidget);
    expect(find.byKey(const Key('report_pending_progress')), findsOneWidget);

    await tester.tap(find.byKey(const Key('report_download_btn_r_done')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(saver.calls, 1);
    expect(
      find.byKey(const Key('report_saved_text_r_done')),
      findsOneWidget,
    );

    await tester.drag(
      find.byKey(const Key('reports_list_view')),
      const Offset(0, -300),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('report_retry_btn_r_fail')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.text('Request report again?'), findsOneWidget);
    await tester.tap(find.text('Request again').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(repo.requestCalls, 1);
    expect(find.text('New report requested'), findsOneWidget);
  });

  testWidgets('handles initial error with Retry', (tester) async {
    final failingRepo = _ErrorOnceRepo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reportRepositoryProvider.overrideWithValue(failingRepo),
          authControllerProvider.overrideWith(_FakeAuthController.new),
          selectedVehicleProvider.overrideWith(_FixedVehicleNotifier.new),
        ],
        child: const MaterialApp(home: ReportsPage()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Retry'), findsOneWidget);
    failingRepo.shouldFail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(find.text('No reports yet'), findsOneWidget);
  });

  testWidgets('keeps polling active after submitting ReportRequestSheet from ReportsPage', (tester) async {
    final repo = _FakeReportRepo();
    final router = GoRouter(
      initialLocation: '/analytics/reports',
      routes: [
        GoRoute(
          path: '/analytics/reports',
          builder: (_, _) => const ReportsPage(),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reportRepositoryProvider.overrideWithValue(repo),
          authControllerProvider.overrideWith(_FakeAuthController.new),
          selectedVehicleProvider.overrideWith(_FixedVehicleNotifier.new),
        ],
        child: MaterialApp.router(
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('reports_generate_action_btn')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('report_submit_btn')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // Update fake repo so next poll returns completed
    repo.items = [
      Report(
        reportId: 'rpt_retry_1',
        vehicleId: 'veh_1',
        reportType: ReportType.trip,
        format: ReportFormat.pdf,
        from: DateTime(2026, 11, 24),
        to: DateTime(2026, 11, 30),
        status: ReportStatus.completed,
        requestedAt: DateTime(2026, 11, 30, 12),
        completedAt: DateTime(2026, 11, 30, 12, 1),
        downloadUrl: '/reports/rpt_retry_1/download',
      ),
    ];

    // Advance past initial 3s poll interval
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();

    expect(find.text('Completed'), findsOneWidget);
    expect(find.byKey(const Key('report_download_btn_rpt_retry_1')), findsOneWidget);
  });
}

class _ErrorOnceRepo extends _FakeReportRepo {
  bool shouldFail = true;

  @override
  Future<PagedResult<Report>> listReports({
    String? vehicleId,
    ReportStatus? status,
    int? page,
    int? pageSize,
    String? sort,
  }) async {
    if (shouldFail) throw AppError.noConnection();
    return super.listReports(
      vehicleId: vehicleId,
      status: status,
      page: page,
      pageSize: pageSize,
      sort: sort,
    );
  }
}
