import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:xev9s_app/features/vehicles/application/vehicles_controller.dart';
import 'package:xev9s_app/features/vehicles/data/vehicle_repository.dart';
import 'package:xev9s_app/features/vehicles/domain/association_status.dart';
import 'package:xev9s_app/features/vehicles/domain/vehicle_summary.dart';
import 'package:xev9s_app/features/vehicles/presentation/vehicles_page.dart';
import 'package:xev9s_app/features/vehicles/selected_vehicle_provider.dart';

class _MockVehicleNicknameRepository extends Mock
    implements VehicleNicknameRepository {}

class _FakeVehiclesController extends VehiclesController {
  int refreshCalls = 0;

  @override
  FutureOr<List<VehicleSummary>> build() async => const [
        VehicleSummary(
          vehicleId: 'veh_1',
          name: 'Old Name',
          model: 'XEV 9S',
          identifier: 'veh_1',
          associationStatus: AssociationStatus.associated,
        ),
      ];

  @override
  Future<void> refresh() async {
    refreshCalls++;
  }
}

class _FakeSelectedVehicle extends SelectedVehicleNotifier {
  @override
  String? build() => 'veh_1';

  @override
  Future<void> clear() async {
    state = null;
  }
}

void main() {
  testWidgets('edits vehicle nickname via dialog and refreshes vehicles', (tester) async {
    final nicknameRepo = _MockVehicleNicknameRepository();
    final vehiclesCtrl = _FakeVehiclesController();

    when(() => nicknameRepo.updateVehicleName('veh_1', 'My Blue XEV')).thenAnswer(
      (_) async => const VehicleSummary(
        vehicleId: 'veh_1',
        name: 'My Blue XEV',
        model: 'XEV 9S',
        identifier: 'veh_1',
        associationStatus: AssociationStatus.associated,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vehiclesControllerProvider.overrideWith(() => vehiclesCtrl),
          vehicleNicknameRepositoryProvider.overrideWithValue(nicknameRepo),
          selectedVehicleProvider.overrideWith(_FakeSelectedVehicle.new),
        ],
        child: const MaterialApp(home: VehiclesPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('edit_vehicle_name_veh_1')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const Key('vehicle_nickname_field')),
      'My Blue XEV',
    );
    await tester.tap(find.byKey(const Key('save_vehicle_nickname_button')));
    await tester.pumpAndSettle();

    verify(() => nicknameRepo.updateVehicleName('veh_1', 'My Blue XEV'))
        .called(1);
    expect(vehiclesCtrl.refreshCalls, 1);
    expect(find.text('Vehicle nickname updated'), findsOneWidget);
  });

  testWidgets('removes vehicle via confirmation dialog and refreshes vehicles', (tester) async {
    final nicknameRepo = _MockVehicleNicknameRepository();
    final vehiclesCtrl = _FakeVehiclesController();

    when(() => nicknameRepo.removeVehicle('veh_1')).thenAnswer((_) async {});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vehiclesControllerProvider.overrideWith(() => vehiclesCtrl),
          vehicleNicknameRepositoryProvider.overrideWithValue(nicknameRepo),
          selectedVehicleProvider.overrideWith(_FakeSelectedVehicle.new),
        ],
        child: const MaterialApp(home: VehiclesPage()),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('remove_vehicle_veh_1')));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    verify(() => nicknameRepo.removeVehicle('veh_1')).called(1);
    expect(vehiclesCtrl.refreshCalls, 1);
    expect(find.text('Old Name removed'), findsOneWidget);
  });
}
