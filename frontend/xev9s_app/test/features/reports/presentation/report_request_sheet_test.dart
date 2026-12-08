import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xev9s_app/core/network/api_exception.dart';
import 'package:xev9s_app/core/network/api_response.dart';
import 'package:xev9s_app/features/auth/application/auth_controller.dart';
import 'package:xev9s_app/features/auth/domain/user_summary.dart';
import 'package:xev9s_app/features/reports/data/report_repository.dart';
import 'package:xev9s_app/features/reports/domain/report.dart';
import 'package:xev9s_app/features/reports/presentation/widgets/report_request_sheet.dart';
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

class _FakeReportRepo implements ReportRepository {
  int submitCount = 0;
  Future<Report> Function(CreateReportInput input)? onSubmit;

  @override
  Future<Report> requestReport(CreateReportInput input) {
    submitCount++;
    if (onSubmit != null) return onSubmit!(input);
    return Future.value(
      Report(
        reportId: 'rpt_1',
        vehicleId: input.vehicleId,
        reportType: input.reportType,
        format: input.format,
        from: input.from,
        to: input.to,
        status: ReportStatus.requested,
        requestedAt: DateTime(2026, 11, 30),
      ),
    );
  }

  @override
  Future<PagedResult<Report>> listReports({
    String? vehicleId,
    ReportStatus? status,
    int? page,
    int? pageSize,
    String? sort,
  }) async =>
      const PagedResult(items: []);

  @override
  Future<Report> getReport(String reportId) => throw UnimplementedError();

  @override
  Future<DownloadedFile> download(String reportId, {Report? reportHint}) async =>
      DownloadedFile(
        bytes: Uint8List(0),
        fileName: 'a.pdf',
        mimeType: 'application/pdf',
      );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('submits valid report, shows snackbar, and navigates on success',
      (tester) async {
    final repo = _FakeReportRepo();
    final router = GoRouter(
      initialLocation: '/analytics',
      routes: [
        GoRoute(
          path: '/analytics',
          builder: (context, _) => Scaffold(
            body: Builder(
              builder: (ctx) => ElevatedButton(
                onPressed: () => showReportRequestSheet(
                  ctx,
                  initialFrom: DateTime(2026, 11, 10),
                  initialTo: DateTime(2026, 11, 16),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
          routes: [
            GoRoute(
              path: 'reports',
              builder: (_, _) => const Scaffold(body: Text('Reports Dest')),
            ),
          ],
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
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('10 Nov 2026 - 16 Nov 2026'), findsOneWidget);

    await tester.tap(find.byKey(const Key('report_submit_btn')));
    await tester.pumpAndSettle();

    expect(repo.submitCount, 1);
    expect(find.text('Report requested'), findsOneWidget);
    expect(find.text('Reports Dest'), findsOneWidget);
  });

  testWidgets('surfaces server error inline and preserves user input',
      (tester) async {
    final repo = _FakeReportRepo()
      ..onSubmit = (_) async => throw AppError.noConnection();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reportRepositoryProvider.overrideWithValue(repo),
          authControllerProvider.overrideWith(_FakeAuthController.new),
          selectedVehicleProvider.overrideWith(_FixedVehicleNotifier.new),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: ReportRequestSheet(
              initialFrom: DateTime(2026, 11, 10),
              initialTo: DateTime(2026, 11, 16),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Energy'));
    await tester.tap(find.text('CSV'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('report_submit_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('report_submit_error')), findsOneWidget);
    expect(find.text('10 Nov 2026 - 16 Nov 2026'), findsOneWidget);
  });
}
