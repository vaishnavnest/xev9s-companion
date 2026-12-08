import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/widgets/app_notification_banner.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/utils/validators.dart';
import '../../../../shared/widgets/confirm_dialog.dart';
import '../../domain/charging_schedule.dart';
import '../../domain/day_of_week.dart';
import '../providers/charging_overview_provider.dart';

class ScheduleEditorDraft {
  const ScheduleEditorDraft({
    required this.enabled,
    required this.startTime,
    required this.endTime,
    required this.selectedDays,
  });

  static const Set<DayOfWeek> weekdays = {
    DayOfWeek.mon,
    DayOfWeek.tue,
    DayOfWeek.wed,
    DayOfWeek.thu,
    DayOfWeek.fri,
  };

  static const Set<DayOfWeek> allDays = {
    ...weekdays,
    DayOfWeek.sat,
    DayOfWeek.sun,
  };

  factory ScheduleEditorDraft.fromInitial(ChargingSchedule? schedule) {
    return ScheduleEditorDraft(
      enabled: schedule?.enabled ?? true,
      startTime: schedule?.startTime ?? const ScheduleTime(hour: 22, minute: 0),
      endTime: schedule?.endTime ?? const ScheduleTime(hour: 6, minute: 0),
      selectedDays: schedule?.daysOfWeek.isNotEmpty == true
          ? Set<DayOfWeek>.from(schedule!.daysOfWeek)
          : Set<DayOfWeek>.from(weekdays),
    );
  }

  final bool enabled;
  final ScheduleTime startTime;
  final ScheduleTime endTime;
  final Set<DayOfWeek> selectedDays;

  ChargingSchedule toSchedule() => ChargingSchedule(
    enabled: enabled,
    startTime: startTime,
    endTime: endTime,
    daysOfWeek: selectedDays,
  );

  bool hasChangedFrom(ChargingSchedule? init) {
    if (init == null) return true;
    return enabled != init.enabled ||
        startTime != init.startTime ||
        endTime != init.endTime ||
        selectedDays.length != init.daysOfWeek.length ||
        !selectedDays.containsAll(init.daysOfWeek);
  }

  String? get validationError =>
      Validators.scheduleTimes(startTime.toApi(), endTime.toApi()) ??
      Validators.scheduleDays(selectedDays, enabled);

  bool get isOvernight =>
      (endTime.hour < startTime.hour) ||
      (endTime.hour == startTime.hour && endTime.minute < startTime.minute);
}

String formatScheduleSaveError(Object error) =>
    error is AppError ? error.displayMessage : error.toString();

Future<String?> saveChargingSchedule({
  required WidgetRef ref,
  required BuildContext context,
  required bool Function() isMounted,
  required ChargingSchedule schedule,
  required bool isVehicleOffline,
}) async {
  try {
    await ref.read(chargingOverviewProvider.notifier).saveSchedule(schedule);
    if (!isMounted() || !context.mounted) return null;
    Navigator.of(context).pop();
    final confirmation = isVehicleOffline
        ? 'Saved. It will apply when the vehicle is back online.'
        : 'Charging schedule saved.';
    showAppNotificationBanner(
      messenger: ScaffoldMessenger.of(context),
      title: confirmation,
      icon: Icons.check_circle_rounded,
    );
    return null;
  } catch (e) {
    return formatScheduleSaveError(e);
  }
}

Future<bool> confirmDiscardScheduleChanges(BuildContext context) {
  return ConfirmDialog.show(
    context,
    title: 'Discard changes?',
    content: 'You have unsaved changes to your schedule. Are you sure you want to discard them?',
    confirmLabel: 'Discard',
    cancelLabel: 'Keep editing',
    isDestructive: true,
  );
}

Future<bool> confirmDeleteChargingSchedule(BuildContext context) {
  return ConfirmDialog.show(
    context,
    title: 'Delete schedule?',
    content:
        'Are you sure you want to remove your recurring charging schedule?',
    confirmLabel: 'Delete',
    isDestructive: true,
  );
}

Future<String?> deleteChargingSchedule({
  required WidgetRef ref,
  required BuildContext context,
  required bool Function() isMounted,
  required bool isVehicleOffline,
}) async {
  try {
    await ref.read(chargingOverviewProvider.notifier).deleteSchedule();
    if (!isMounted() || !context.mounted) return null;
    Navigator.of(context).pop();
    final confirmation = isVehicleOffline
        ? 'Saved. It will apply when the vehicle is back online.'
        : 'Charging schedule deleted.';
    showAppNotificationBanner(
      messenger: ScaffoldMessenger.of(context),
      title: confirmation,
      icon: Icons.check_circle_rounded,
    );
    return null;
  } catch (e) {
    return formatScheduleSaveError(e);
  }
}
