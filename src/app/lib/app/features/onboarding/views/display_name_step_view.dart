import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/inputs/labeled_text_field.dart';
import '../../../ui_kit/foundations/app_colors.dart';
import '../../../ui_kit/foundations/app_spacing.dart';
import 'onboarding_step_layout.dart';

const _progressIndicatorSize = 24.0;

class DisplayNameStepView extends StatelessWidget {
  const DisplayNameStepView({
    required this.controller,
    required this.maxLength,
    required this.isSubmitting,
    required this.onChanged,
    required this.onSubmit,
    this.errorText,
    this.onContinueOffline,
    this.onSignOut,
    super.key,
  });

  final TextEditingController controller;
  final int maxLength;
  final bool isSubmitting;
  final String? errorText;
  final ValueChanged<String> onChanged;

  /// `null` while the name cannot be submitted.
  final VoidCallback? onSubmit;

  /// Offered only while set, like [onSignOut].
  final VoidCallback? onContinueOffline;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.onboarding.displayName;
    final textTheme = TextTheme.of(context);
    return OnboardingStepLayout(
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(translations.title, style: textTheme.displaySmall),
          ),
          const SizedBox(height: AppSpacing.space8),
          Text(
            translations.description,
            style: textTheme.bodyMedium?.copyWith(
              color: context.colors.inkSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.space20),
          LabeledTextField(
            label: context.t.displayName.label,
            controller: controller,
            maxLength: maxLength,
            errorText: errorText,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onChanged: onChanged,
            onSubmitted: (_) => onSubmit?.call(),
          ),
        ],
      ),
      pinnedBottom: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.space8,
        children: [
          FilledButton(
            onPressed: onSubmit,
            child: isSubmitting
                ? const SizedBox.square(
                    dimension: _progressIndicatorSize,
                    child: CircularProgressIndicator(),
                  )
                : Text(translations.confirm),
          ),
          if (onContinueOffline case final onContinueOffline?)
            TextButton(
              onPressed: onContinueOffline,
              child: Text(translations.continueOffline),
            ),
          if (onSignOut case final onSignOut?)
            TextButton(
              onPressed: onSignOut,
              child: Text(context.t.settings.account.signOut),
            ),
        ],
      ),
    );
  }
}
