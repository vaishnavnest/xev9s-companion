import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/utils/validators.dart';
import '../../application/profile_provider.dart';
import '../../domain/user_profile.dart';
import '../profile_view_model.dart';

/// Card containing the account details header, error banner, name/email
/// fields, and save button for [EditProfilePage].
class EditProfileFormCard extends StatelessWidget {
  const EditProfileFormCard({
    super.key,
    required this.profile,
    required this.saveState,
    required this.nameController,
    required this.canSubmit,
    required this.onNameChanged,
    required this.onSave,
  });

  final UserProfile profile;
  final ProfileSaveState saveState;
  final TextEditingController nameController;
  final bool canSubmit;
  final VoidCallback onNameChanged;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fieldError = saveState.fieldErrors['name'];
    final bannerError = fieldError == null ? saveState.displayError : null;
    final initialsText = ProfileViewModel.initials(
      nameController.text.isNotEmpty ? nameController.text : profile.name,
    );

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: colors.primary, width: 1.5),
                  ),
                  child: Text(
                    initialsText,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colors.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Account details',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Update your display name',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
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
              controller: nameController,
              enabled: !saveState.isSaving,
              maxLength: AppConstants.maxNameLength,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: 'Name',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                errorText: fieldError,
              ),
              validator: Validators.profileName,
              onChanged: (_) => onNameChanged(),
              onFieldSubmitted: (_) {
                if (canSubmit) onSave();
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('edit_profile_email_field'),
              initialValue: profile.email,
              readOnly: true,
              enabled: false,
              decoration: InputDecoration(
                labelText: 'Email',
                helperText: "Email can't be changed",
                prefixIcon: const Icon(Icons.lock_outline),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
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
                  style: FilledButton.styleFrom(shape: const StadiumBorder()),
                  onPressed: canSubmit ? onSave : null,
                  child: saveState.isSaving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
