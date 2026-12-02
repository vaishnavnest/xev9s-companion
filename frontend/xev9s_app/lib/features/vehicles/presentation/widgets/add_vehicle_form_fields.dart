import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/validators.dart';

/// Form header, error banner, input fields, and submit button for
/// [AddVehiclePage].
class AddVehicleFormFields extends StatelessWidget {
  const AddVehicleFormFields({
    super.key,
    required this.identifierController,
    required this.pairingCodeController,
    required this.codeFocusNode,
    required this.bannerError,
    required this.fieldErrors,
    required this.isLoading,
    required this.isFormInputValid,
    required this.onSubmit,
  });

  final TextEditingController identifierController;
  final TextEditingController pairingCodeController;
  final FocusNode codeFocusNode;
  final String? bannerError;
  final Map<String, String> fieldErrors;
  final bool isLoading;
  final bool isFormInputValid;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Pair Your XEV 9S',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'Enter your vehicle identifier and pairing code shown on the in-vehicle display.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        if (bannerError != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.error_outline_rounded,
                  size: 20,
                  color: theme.colorScheme.onErrorContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    bannerError!,
                    style: TextStyle(
                      color: theme.colorScheme.onErrorContainer,
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        TextFormField(
          key: const Key('add-vehicle-identifier'),
          controller: identifierController,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Vehicle identifier (VIN)',
            hintText: 'e.g. XEV9S-2026-0001',
            prefixIcon: const Icon(Icons.pin_outlined),
            border: const OutlineInputBorder(),
            errorText:
                fieldErrors['vehicleIdentifier'] ?? fieldErrors['identifier'],
          ),
          validator: (val) => Validators.required(val, 'Vehicle identifier'),
          onFieldSubmitted: (_) => codeFocusNode.requestFocus(),
        ),
        const SizedBox(height: 16),
        TextFormField(
          key: const Key('add-vehicle-code'),
          controller: pairingCodeController,
          focusNode: codeFocusNode,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          maxLength: AppConstants.pairingCodeLength,
          decoration: InputDecoration(
            labelText: 'Pairing code',
            hintText: '6-digit numeric code',
            prefixIcon: const Icon(Icons.lock_clock_outlined),
            border: const OutlineInputBorder(),
            errorText: fieldErrors['pairingCode'],
          ),
          validator: (val) =>
              Validators.required(val, 'Pairing code') ??
              Validators.digitsOnly(val) ??
              Validators.exactLength(
                val,
                AppConstants.pairingCodeLength,
                'Must be exactly ${AppConstants.pairingCodeLength} digits.',
              ),
          onFieldSubmitted: (_) => onSubmit(),
        ),
        const SizedBox(height: 24),
        SizedBox(
          height: 48,
          child: FilledButton(
            key: const Key('add-vehicle-submit'),
            onPressed: (isFormInputValid && !isLoading) ? onSubmit : null,
            child: isLoading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Add Vehicle'),
          ),
        ),
      ],
    );
  }
}
