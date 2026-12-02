import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/charging_schedule.dart';
import '../../domain/day_of_week.dart';
import '../charging_display_helpers.dart';
import 'schedule_editor_actions.dart';
import 'schedule_editor_form.dart';

/// Bottom sheet or dialog for creating, editing, and deleting a recurring charging schedule.
class ScheduleEditorSheet extends ConsumerStatefulWidget {
  const ScheduleEditorSheet({
    super.key,
    this.initialSchedule,
    this.isVehicleOffline = false,
  });

  final ChargingSchedule? initialSchedule;
  final bool isVehicleOffline;

  static Future<void> show(
    BuildContext context, {
    ChargingSchedule? initialSchedule,
    bool isVehicleOffline = false,
  }) => presentScheduleEditor(
    context,
    ScheduleEditorSheet(
      initialSchedule: initialSchedule,
      isVehicleOffline: isVehicleOffline,
    ),
  );

  @override
  ConsumerState<ScheduleEditorSheet> createState() =>
      _ScheduleEditorSheetState();
}

class _ScheduleEditorSheetState extends ConsumerState<ScheduleEditorSheet> {
  late bool _enabled;
  late ScheduleTime _startTime;
  late ScheduleTime _endTime;
  late Set<DayOfWeek> _selectedDays;
  String? _errorMessage;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final draft = ScheduleEditorDraft.fromInitial(widget.initialSchedule);
    _enabled = draft.enabled;
    _startTime = draft.startTime;
    _endTime = draft.endTime;
    _selectedDays = draft.selectedDays;
  }

  ScheduleEditorDraft get _draft => ScheduleEditorDraft(
    enabled: _enabled,
    startTime: _startTime,
    endTime: _endTime,
    selectedDays: _selectedDays,
  );

  Future<bool> _onWillPop() async {
    if (!_draft.hasChangedFrom(widget.initialSchedule) || _isSaving) {
      return true;
    }
    return confirmDiscardScheduleChanges(context);
  }

  Future<void> _pickTime(
    ScheduleTime current,
    ValueChanged<ScheduleTime> onPicked,
  ) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
    );
    if (picked != null) {
      setState(() {
        onPicked(ScheduleTime(hour: picked.hour, minute: picked.minute));
        _errorMessage = null;
      });
    }
  }

  Future<void> _save() async {
    final draft = _draft;
    if (draft.validationError != null ||
        !draft.hasChangedFrom(widget.initialSchedule) ||
        _isSaving) {
      return;
    }
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    final err = await saveChargingSchedule(
      ref: ref,
      context: context,
      isMounted: () => mounted,
      schedule: draft.toSchedule(),
      isVehicleOffline: widget.isVehicleOffline,
    );
    if (err != null && mounted) {
      setState(() {
        _isSaving = false;
        _errorMessage = err;
      });
    }
  }

  Future<void> _deleteSchedule() async {
    final confirmed = await confirmDeleteChargingSchedule(context);
    if (!confirmed || !mounted) return;
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    final err = await deleteChargingSchedule(
      ref: ref,
      context: context,
      isMounted: () => mounted,
      isVehicleOffline: widget.isVehicleOffline,
    );
    if (err != null && mounted) {
      setState(() {
        _isSaving = false;
        _errorMessage = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final draft = _draft;
    final hasChanged = draft.hasChangedFrom(widget.initialSchedule);
    final validationError = draft.validationError;
    final summary = ChargingDisplayHelpers.formatScheduleSummary(
      draft.toSchedule(),
    );

    return PopScope(
      canPop: !hasChanged || _isSaving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final shouldPop = await _onWillPop();
        if (shouldPop && context.mounted) Navigator.of(context).pop();
      },
      child: ScheduleEditorForm(
        enabled: _enabled,
        startTime: _startTime,
        endTime: _endTime,
        selectedDays: _selectedDays,
        isOvernight: draft.isOvernight,
        isSaving: _isSaving,
        summary: summary,
        validationError: validationError,
        errorMessage: _errorMessage,
        showDelete: widget.initialSchedule != null,
        canSave: hasChanged && validationError == null && !_isSaving,
        onClose: () async {
          final shouldPop = await _onWillPop();
          if (shouldPop && context.mounted) Navigator.of(context).pop();
        },
        onEnabledChanged: (val) => setState(() {
          _enabled = val;
          _errorMessage = null;
        }),
        onPickStart: () => _pickTime(_startTime, (t) => _startTime = t),
        onPickEnd: () => _pickTime(_endTime, (t) => _endTime = t),
        onSelectWeekdays: () => setState(() {
          _selectedDays = Set<DayOfWeek>.from(ScheduleEditorDraft.weekdays);
          _errorMessage = null;
        }),
        onSelectAllDays: () => setState(() {
          _selectedDays = Set<DayOfWeek>.from(ScheduleEditorDraft.allDays);
          _errorMessage = null;
        }),
        onToggleDay: (day, selected) => setState(() {
          selected ? _selectedDays.add(day) : _selectedDays.remove(day);
          _errorMessage = null;
        }),
        onDelete: _deleteSchedule,
        onSave: _save,
      ),
    );
  }
}
