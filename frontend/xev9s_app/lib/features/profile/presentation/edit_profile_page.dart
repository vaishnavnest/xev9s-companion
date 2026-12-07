import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/app_notification_banner.dart';
import '../../../core/utils/validators.dart';
import '../../../shared/widgets/async_value_view.dart';
import '../../../shared/widgets/confirm_dialog.dart';
import '../application/profile_provider.dart';
import '../domain/user_profile.dart';
import 'profile_view_model.dart';
import 'widgets/edit_profile_form_card.dart';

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

  void _popOrGoProfile() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/profile');
    }
  }

  Future<void> _handleBack() async {
    if (_isDirty && !_allowLeave) {
      final discard = await _confirmDiscard();
      if (!discard || !mounted) return;
    }
    _popOrGoProfile();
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
      showAppNotificationBanner(
        messenger: ScaffoldMessenger.of(context),
        title: 'Profile updated',
        icon: Icons.check_circle_rounded,
      );
      _popOrGoProfile();
    }
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(profileProvider);
    final saveState = ref.watch(profileSaveStateProvider);

    return PopScope(
      canPop: !_isDirty || _allowLeave || saveState.isSaving,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await _confirmDiscard();
        if (discard && mounted) _popOrGoProfile();
      },
      child: Scaffold(
        body: AsyncValueView<UserProfile>(
          value: profileAsync,
          onRetry: () => ref.read(profileProvider.notifier).refresh(),
          data: (profile) {
            _initFromProfile(profile);
            final nameValidationError = Validators.profileName(
              _nameController.text,
            );
            final canSubmit =
                nameValidationError == null && _isDirty && !saveState.isSaving;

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
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            key: const Key('edit_profile_back_btn'),
                            onPressed: _handleBack,
                            icon: const Icon(Icons.arrow_back, size: 18),
                            label: const Text('Back to Profile'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        EditProfileFormCard(
                          profile: profile,
                          saveState: saveState,
                          nameController: _nameController,
                          canSubmit: canSubmit,
                          onNameChanged: () {
                            if (saveState.error != null) {
                              ref
                                  .read(profileProvider.notifier)
                                  .clearSaveError();
                            }
                            setState(() {});
                          },
                          onSave: _handleSave,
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
