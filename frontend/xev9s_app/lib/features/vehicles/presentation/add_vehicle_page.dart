import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/app_notification_banner.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/utils/validators.dart';
import '../application/vehicles_controller.dart';
import 'widgets/add_vehicle_form_fields.dart';

class AddVehiclePage extends ConsumerStatefulWidget {
  const AddVehiclePage({super.key});

  @override
  ConsumerState<AddVehiclePage> createState() => _AddVehiclePageState();
}

class _AddVehiclePageState extends ConsumerState<AddVehiclePage> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _pairingCodeController = TextEditingController();
  final _codeFocusNode = FocusNode();

  bool _isLoading = false;
  String? _bannerError;
  Map<String, String> _fieldErrors = {};
  bool _hasUserInteracted = false;

  @override
  void initState() {
    super.initState();
    _identifierController.addListener(_onFieldChanged);
    _pairingCodeController.addListener(_onFieldChanged);
  }

  void _onFieldChanged() {
    setState(() {
      _bannerError = null;
      _fieldErrors = {};
    });
  }

  @override
  void dispose() {
    _identifierController.dispose();
    _pairingCodeController.dispose();
    _codeFocusNode.dispose();
    super.dispose();
  }

  bool get _isFormInputValid {
    final idErr = Validators.required(
      _identifierController.text,
      'Vehicle identifier',
    );
    final codeErr =
        Validators.required(_pairingCodeController.text, 'Pairing code') ??
        Validators.digitsOnly(_pairingCodeController.text) ??
        Validators.exactLength(
          _pairingCodeController.text,
          AppConstants.pairingCodeLength,
          'Pairing code must be exactly ${AppConstants.pairingCodeLength} digits.',
        );
    return idErr == null && codeErr == null;
  }

  Future<void> _submit() async {
    setState(() => _hasUserInteracted = true);
    if (!_formKey.currentState!.validate() || _isLoading) return;

    setState(() {
      _isLoading = true;
      _bannerError = null;
      _fieldErrors = {};
    });

    try {
      await ref
          .read(vehiclesControllerProvider.notifier)
          .associate(
            identifier: _identifierController.text,
            pairingCode: _pairingCodeController.text,
          );

      if (!mounted) return;
      showAppNotificationBanner(
        messenger: ScaffoldMessenger.of(context),
        title: 'Vehicle added',
        icon: Icons.directions_car_rounded,
      );
      context.pop();
    } on AppError catch (e) {
      if (!mounted) return;
      setState(() {
        _bannerError = e.displayMessage;
        _fieldErrors = e.fieldErrors;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _bannerError = 'Something went wrong. Please try again.';
      });
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Add Vehicle')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _formKey,
                autovalidateMode: _hasUserInteracted
                    ? AutovalidateMode.onUserInteraction
                    : AutovalidateMode.disabled,
                child: AddVehicleFormFields(
                  identifierController: _identifierController,
                  pairingCodeController: _pairingCodeController,
                  codeFocusNode: _codeFocusNode,
                  bannerError: _bannerError,
                  fieldErrors: _fieldErrors,
                  isLoading: _isLoading,
                  isFormInputValid: _isFormInputValid,
                  onSubmit: _submit,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
