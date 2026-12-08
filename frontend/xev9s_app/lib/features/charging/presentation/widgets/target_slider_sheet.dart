import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/widgets/app_notification_banner.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/utils/validators.dart';
import '../providers/charging_overview_provider.dart';
import 'target_slider_controls.dart';

/// Modal bottom sheet or dialog allowing user to adjust their vehicle charging target percentage.
class TargetSliderSheet extends ConsumerStatefulWidget {
  const TargetSliderSheet({
    super.key,
    required this.initialTarget,
    this.currentBatteryPercent,
    this.isVehicleOffline = false,
  });

  final int? initialTarget;
  final double? currentBatteryPercent;
  final bool isVehicleOffline;

  static Future<void> show(
    BuildContext context, {
    required int? initialTarget,
    double? currentBatteryPercent,
    bool isVehicleOffline = false,
  }) => showTargetSliderModal(
    context,
    sheet: TargetSliderSheet(
      initialTarget: initialTarget,
      currentBatteryPercent: currentBatteryPercent,
      isVehicleOffline: isVehicleOffline,
    ),
  );

  @override
  ConsumerState<TargetSliderSheet> createState() => _TargetSliderSheetState();
}

class _TargetSliderSheetState extends ConsumerState<TargetSliderSheet> {
  late int _selectedTarget;
  late final TextEditingController _textController;
  String? _inlineError;
  String? _serverErrorMessage;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final defaultVal = widget.initialTarget ?? 80;
    _selectedTarget = defaultVal.clamp(
      AppConstants.chargingTargetMin,
      AppConstants.chargingTargetMax,
    );
    _textController = TextEditingController(text: '$_selectedTarget');
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  bool get _hasChanged => _selectedTarget != widget.initialTarget;

  bool get _isValid =>
      Validators.chargingTarget(_selectedTarget) == null &&
      _inlineError == null;

  void _onSliderChanged(double value) {
    final rounded = value.round();
    setState(() {
      _selectedTarget = rounded;
      _textController.text = '$rounded';
      _inlineError = null;
      _serverErrorMessage = null;
    });
  }

  void _onTextChanged(String text) {
    final parsed = int.tryParse(text.trim());
    setState(() {
      if (parsed == null) {
        _inlineError = 'Please enter a valid number.';
      } else {
        _inlineError = Validators.chargingTarget(parsed);
        if (_inlineError == null) _selectedTarget = parsed;
      }
      _serverErrorMessage = null;
    });
  }

  Future<void> _save() async {
    if (!_isValid || !_hasChanged || _isSaving) return;

    setState(() {
      _isSaving = true;
      _serverErrorMessage = null;
    });

    try {
      final updated = await ref
          .read(chargingOverviewProvider.notifier)
          .setTarget(_selectedTarget);
      if (!mounted) return;
      Navigator.of(context).pop();

      final confirmation = widget.isVehicleOffline
          ? 'Saved. It will apply when the vehicle is back online.'
          : 'Charging target set to ${updated.targetPercent ?? _selectedTarget}%.';

      showAppNotificationBanner(
        messenger: ScaffoldMessenger.of(context),
        title: confirmation,
        icon: Icons.bolt_rounded,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _serverErrorMessage = e is AppError
            ? (e.message.isNotEmpty ? e.message : e.displayMessage)
            : e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isBatteryAboveTarget =
        widget.currentBatteryPercent != null &&
        widget.currentBatteryPercent! > _selectedTarget;

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TargetSliderHeader(onClose: () => Navigator.of(context).pop()),
          const SizedBox(height: 24),
          if (_serverErrorMessage != null) ...[
            TargetServerErrorBanner(message: _serverErrorMessage!),
            const SizedBox(height: 16),
          ],
          TargetSliderInputRow(
            selectedTarget: _selectedTarget,
            textController: _textController,
            isSaving: _isSaving,
            onSliderChanged: _onSliderChanged,
            onTextChanged: _onTextChanged,
          ),
          if (_inlineError != null) ...[
            const SizedBox(height: 4),
            Text(
              _inlineError!,
              style: TextStyle(color: theme.colorScheme.error, fontSize: 12),
            ),
          ],
          if (isBatteryAboveTarget && _inlineError == null) ...[
            const SizedBox(height: 8),
            const TargetAboveBatteryWarning(),
          ],
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('target_save_button'),
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            onPressed: (_hasChanged && _isValid && !_isSaving) ? _save : null,
            child: _isSaving
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save Target'),
          ),
        ],
      ),
    );
  }
}
