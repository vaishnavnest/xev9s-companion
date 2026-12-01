import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../application/profile_provider.dart';
import '../domain/user_profile.dart';
import 'profile_view_model.dart';

/// Edit profile screen (`/profile/edit`, UC-09).
class EditProfilePage extends ConsumerStatefulWidget {
  const EditProfilePage({super.key});

  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  String? _initialName;
  bool _allowLeave = false;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  bool get _isDirty =>
      _initialName != null &&
      ProfileViewModel.isEditProfileDirty(_nameController.text, _initialName!);

  void _initFromProfile(UserProfile profile) {
    if (_initialName == null) {
      _initialName = profile.name;
      _nameController.text = profile.name;
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_isDirty || _allowLeave) return true;
    final discard = await ConfirmDialog.show(
      context,
      title: 'Discard changes?',
      content: 'You have unsaved changes to your profile.',
      confirmLabel: 'Discard',
      cancelLabel: 'Keep editing',
      isDestructive: true,
    );
    if (discard && mounted) {
      setState(() => _allowLeave = true);
    }
    return discard;
  }

  Future<void> _handleSave() async {
    final saveState = ref.read(profileSaveStateProvider);
    if (saveState.isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final ok = await ref
        .read(profileProvider.notifier)
        .updateName(_nameController.text.trim());
    if (!mounted) return;
    if (ok) {
      setState(() => _allowLeave = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile updated')),
      );
      if (context.canPop()) {
        context.pop();
      } else {
        context.go('/profile');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(profileProvider);
    final saveState = ref.watch(profileSaveStateProvider);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return PopScope(
      canPop: !_isDirty || _allowLeave || saveState.isSaving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await _confirmDiscard();
        if (discard && context.mounted) {
          if (context.canPop()) {
            context.pop();
          } else {
            context.go('/profile');
          }
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Edit profile'),
          leading: IconButton(
            key: const Key('edit_profile_back_btn'),
            icon: const Icon(Icons.arrow_back),
            tooltip: 'Back',
            onPressed: () async {
              if (_isDirty && !_allowLeave) {
                final discard = await _confirmDiscard();
                if (!discard || !context.mounted) return;
              }
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/profile');
              }
            },
          ),
        ),
        body: AsyncValueView<UserProfile>(
          value: profileAsync,
          onRetry: () => ref.read(profileProvider.notifier).refresh(),
          data: (profile) {
            _initFromProfile(profile);
            final nameValidationError =
                Validators.profileName(_nameController.text);
            final canSubmit = nameValidationError == null &&
                _isDirty &&
                !saveState.isSaving;
            final fieldError = saveState.fieldErrors['name'];
            final bannerError =
                fieldError == null ? saveState.displayError : null;

            return SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: Form(
                    key: _formKey,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (bannerError != null) ...[
                          Container(
                            key: const Key('edit_profile_error_banner'),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colors.errorContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              bannerError,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onErrorContainer,
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        TextFormField(
                          key: const Key('edit_profile_name_field'),
                          controller: _nameController,
                          enabled: !saveState.isSaving,
                          maxLength: AppConstants.maxNameLength,
                          textInputAction: TextInputAction.done,
                          decoration: InputDecoration(
                            labelText: 'Name',
                            border: const OutlineInputBorder(),
                            errorText: fieldError,
                          ),
                          validator: Validators.profileName,
                          onChanged: (_) {
                            if (saveState.error != null) {
                              ref
                                  .read(profileProvider.notifier)
                                  .clearSaveError();
                            }
                            setState(() {});
                          },
                          onFieldSubmitted: (_) {
                            if (canSubmit) _handleSave();
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          key: const Key('edit_profile_email_field'),
                          initialValue: profile.email,
                          readOnly: true,
                          enabled: false,
                          decoration: const InputDecoration(
                            labelText: 'Email',
                            helperText: "Email can't be changed",
                            prefixIcon: Icon(Icons.lock_outline),
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Semantics(
                          button: true,
                          label: 'Save profile',
                          child: SizedBox(
                            height: 48,
                            child: FilledButton(
                              key: const Key('edit_profile_save_btn'),
                              onPressed: canSubmit ? _handleSave : null,
                              child: saveState.isSaving
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Text('Save'),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
