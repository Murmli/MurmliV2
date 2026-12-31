import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/foundations/app_colors.dart';
import '../../../ui_kit/foundations/app_spacing.dart';
import 'brand.dart';
import 'feature_card.dart';
import 'onboarding_step_layout.dart';
import 'start_credits_chip.dart';

class WelcomeStepView extends StatelessWidget {
  const WelcomeStepView({required this.onContinue, super.key});

  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.onboarding;
    final textTheme = TextTheme.of(context);
    return OnboardingStepLayout(
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Brand(),
          const SizedBox(height: AppSpacing.space32),
          Semantics(
            header: true,
            child: Text(translations.headline, style: textTheme.displaySmall),
          ),
          const SizedBox(height: AppSpacing.space16),
          Text(
            translations.subline,
            style: textTheme.bodyLarge?.copyWith(
              color: context.colors.inkSecondary,
            ),
          ),
          const SizedBox(height: AppSpacing.space32),
          const FeatureCard(),
          const SizedBox(height: AppSpacing.space24),
          const StartCreditsChip(),
        ],
      ),
      pinnedBottom: FilledButton(
        onPressed: onContinue,
        child: Text(translations.getStarted),
      ),
    );
  }
}
