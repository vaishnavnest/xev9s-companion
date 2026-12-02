import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_theme.dart';

class RegisterTermsRow extends StatelessWidget {
  const RegisterTermsRow({
    super.key,
    required this.agreedToTerms,
    required this.onChanged,
  });

  final bool agreedToTerms;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bodyColor = isDark
        ? theme.colorScheme.onSurfaceVariant
        : const Color(0xFF475569);
    final linkColor = isDark ? AppTheme.accentColor : const Color(0xFF00838F);
    final controlAccent = isDark
        ? AppTheme.accentColor
        : const Color(0xFF00ACC1);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 22,
          height: 22,
          child: Checkbox(
            value: agreedToTerms,
            onChanged: (val) => onChanged(val ?? false),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(4),
            ),
            activeColor: controlAccent,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Wrap(
              children: [
                Text(
                  'I agree to the ',
                  style: TextStyle(color: bodyColor, fontSize: 13),
                ),
                GestureDetector(
                  onTap: () => context.push('/terms'),
                  child: Text(
                    'Terms of Service',
                    style: TextStyle(
                      color: linkColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                Text(' and ', style: TextStyle(color: bodyColor, fontSize: 13)),
                GestureDetector(
                  onTap: () => context.push('/privacy'),
                  child: Text(
                    'Privacy Policy',
                    style: TextStyle(
                      color: linkColor,
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                ),
                Text('.', style: TextStyle(color: bodyColor, fontSize: 13)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
