import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/utils/validators.dart';
import '../../../vehicles/selected_vehicle_provider.dart';
import '../../application/reports_provider.dart';
import '../../domain/report.dart';

/// Opens [ReportRequestSheet] as a bottom sheet on narrow screens (< 720px)
/// or as a centered dialog on wider screens (>= 720px).
Future<void> showReportRequestSheet(
  BuildContext context, {
  required DateTime initialFrom,
  required DateTime initialTo,
}) {
  final width = MediaQuery.of(context).size.width;
  if (width >= 720) {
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
      setState(() {
        _dateValidationError = validation;
      });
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
    messenger.showSnackBar(
      const SnackBar(content: Text('Report requested')),
    );
    router.go('/analytics/reports');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final requestState = ref.watch(reportRequestControllerProvider);
    final vehicleId = ref.watch(selectedVehicleProvider);
    final dateFmt = DateFormat('d MMM yyyy');
    final isValid =
        _dateValidationError == null && vehicleId != null && vehicleId.isNotEmpty;

    final errorText = switch (requestState.error) {
      final AppError err => err.displayMessage,
      final Object err => err.toString(),
      null => null,
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Generate report',
                  style: theme.textTheme.titleLarge,
                ),
              ),
              IconButton(
                key: const Key('report_sheet_close_btn'),
                onPressed: requestState.isSubmitting
                    ? null
                    : () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
                tooltip: 'Close',
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('Report type', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          SegmentedButton<ReportType>(
            key: const Key('report_type_selector'),
            segments: const [
              ButtonSegment(value: ReportType.trip, label: Text('Trip')),
              ButtonSegment(value: ReportType.energy, label: Text('Energy')),
            ],
            selected: {_reportType},
            onSelectionChanged: requestState.isSubmitting
                ? null
                : (sel) => setState(() => _reportType = sel.first),
          ),
          const SizedBox(height: 16),
          Text('Format', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          SegmentedButton<ReportFormat>(
            key: const Key('report_format_selector'),
            segments: const [
              ButtonSegment(value: ReportFormat.pdf, label: Text('PDF')),
              ButtonSegment(value: ReportFormat.csv, label: Text('CSV')),
            ],
            selected: {_format},
            onSelectionChanged: requestState.isSubmitting
                ? null
                : (sel) => setState(() => _format = sel.first),
          ),
          const SizedBox(height: 16),
          Text('Date range', style: theme.textTheme.labelLarge),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const Key('report_date_range_btn'),
            onPressed: requestState.isSubmitting ? null : _pickDateRange,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              alignment: Alignment.centerLeft,
            ),
            icon: const Icon(Icons.date_range),
            label: Text(
              '${dateFmt.format(_from)} - ${dateFmt.format(_to)}',
            ),
          ),
          if (_dateValidationError != null) ...[
            const SizedBox(height: 6),
            Text(
              _dateValidationError!,
              key: const Key('report_date_validation_error'),
              style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
            ),
          ],
          if (errorText != null) ...[
            const SizedBox(height: 12),
            Container(
              key: const Key('report_submit_error'),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.errorContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                errorText,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onErrorContainer,
                ),
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Reports use kilometres.',
            key: const Key('report_units_note'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            key: const Key('report_submit_btn'),
            onPressed:
                (!isValid || requestState.isSubmitting) ? null : _submit,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: requestState.isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Request report'),
          ),
        ],
      ),
    );
  }
}
