import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/widgets/app_notification_banner.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/utils/validators.dart';
import '../../../vehicles/selected_vehicle_provider.dart';
import '../../application/reports_provider.dart';
import '../../domain/report.dart';
import 'report_request_form.dart';

/// Opens [ReportRequestSheet] as a bottom sheet on narrow screens (< 720px)
/// or as a centered dialog on wider screens (>= 720px).
Future<void> showReportRequestSheet(
  BuildContext context, {
  required DateTime initialFrom,
  required DateTime initialTo,
}) {
  if (MediaQuery.of(context).size.width >= 720) {
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: ReportRequestSheet(
            initialFrom: initialFrom,
            initialTo: initialTo,
            isDialog: true,
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: ReportRequestSheet(
        initialFrom: initialFrom,
        initialTo: initialTo,
        isDialog: false,
      ),
    ),
  );
}

class ReportRequestSheet extends ConsumerStatefulWidget {
  const ReportRequestSheet({
    super.key,
    required this.initialFrom,
    required this.initialTo,
    this.isDialog = false,
  });

  final DateTime initialFrom;
  final DateTime initialTo;
  final bool isDialog;

  @override
  ConsumerState<ReportRequestSheet> createState() => _ReportRequestSheetState();
}

class _ReportRequestSheetState extends ConsumerState<ReportRequestSheet> {
  ReportType _reportType = ReportType.trip;
  ReportFormat _format = ReportFormat.pdf;
  late DateTime _from;
  late DateTime _to;
  String? _dateValidationError;
  ReportsNotifier? _reportsNotifier;

  @override
  void initState() {
    super.initState();
    _from = widget.initialFrom;
    _to = widget.initialTo;
    _dateValidationError = Validators.dateRange(_from, _to);
    _reportsNotifier = ref.read(reportsProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(reportRequestControllerProvider.notifier).clearError();
      _reportsNotifier?.setScreenVisible(true);
    });
  }

  @override
  void dispose() {
    _reportsNotifier?.setScreenVisible(false);
    super.dispose();
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final initialStart = _from.isAfter(today) ? today : _from;
    final initialEnd = _to.isAfter(today)
        ? today
        : (_to.isBefore(initialStart) ? initialStart : _to);

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020, 1, 1),
      lastDate: today,
      initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _from = picked.start;
      _to = picked.end;
      _dateValidationError = Validators.dateRange(_from, _to);
    });
  }

  Future<void> _submit() async {
    final vehicleId = ref.read(selectedVehicleProvider);
    final validation = Validators.dateRange(_from, _to);
    if (validation != null) {
      setState(() => _dateValidationError = validation);
      return;
    }
    if (vehicleId == null || vehicleId.isEmpty) return;

    final created = await ref
        .read(reportRequestControllerProvider.notifier)
        .submit(
          CreateReportInput(
            vehicleId: vehicleId,
            reportType: _reportType,
            format: _format,
            from: _from,
            to: _to,
          ),
        );

    if (!mounted || created == null) return;
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    Navigator.of(context).pop();
    showAppNotificationBanner(
      messenger: messenger,
      title: 'Report requested',
      icon: Icons.description_outlined,
    );
    router.go('/analytics/reports');
  }

  @override
  Widget build(BuildContext context) {
    final requestState = ref.watch(reportRequestControllerProvider);
    final vehicleId = ref.watch(selectedVehicleProvider);
    final isValid =
        _dateValidationError == null &&
        vehicleId != null &&
        vehicleId.isNotEmpty;

    final errorText = switch (requestState.error) {
      final AppError err => err.displayMessage,
      final Object err => err.toString(),
      null => null,
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: ReportRequestFormFields(
        reportType: _reportType,
        format: _format,
        from: _from,
        to: _to,
        dateValidationError: _dateValidationError,
        submitErrorText: errorText,
        isSubmitting: requestState.isSubmitting,
        isValid: isValid,
        onReportTypeChanged: (t) => setState(() => _reportType = t),
        onFormatChanged: (f) => setState(() => _format = f),
        onPickDateRange: _pickDateRange,
        onClose: () => Navigator.of(context).pop(),
        onSubmit: _submit,
      ),
    );
  }
}
