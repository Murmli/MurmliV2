import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../i18n/strings.g.dart';
import '../../ui_kit/foundations/app_colors.dart';
import '../../ui_kit/foundations/app_spacing.dart';
import '../../ui_kit/foundations/app_symbols.dart';
import '../settings/widgets/crash_reporting_switch.dart';
import 'widgets/brand.dart';
import 'widgets/feature_card.dart';
import 'widgets/sign_in_options.dart';

@RoutePage()
class OnboardingPage extends StatelessWidget {
  const OnboardingPage({super.key});

  @override
  Widget build(BuildContext context) {
    final translations = context.t.onboarding;
    final colors = context.colors;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.space24,
                  vertical: AppSpacing.space16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Brand(),
                    const SizedBox(height: AppSpacing.space32),
                    Text(
                      translations.headline,
                      style: TextTheme.of(context).displayMedium,
                    ),
                    const SizedBox(height: AppSpacing.space16),
                    Text(
                      translations.subline,
                      style: TextTheme.of(context).bodyLarge
                          ?.copyWith(color: colors.inkSecondary),
                    ),
                    const SizedBox(height: AppSpacing.space32),
                    const FeatureCard(),
                    const SizedBox(height: AppSpacing.space24),
                    Center(
                      child: Chip(
                        avatar: const Icon(Symbols.adjust_rounded),
                        label: Text(translations.startTokens),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Material(
              color: colors.background,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.space24,
                  AppSpacing.space12,
                  AppSpacing.space24,
                  AppSpacing.space16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SignInOptions(),
                    const SizedBox(height: AppSpacing.space16),
                    const CrashReportingSwitch(),
                    const SizedBox(height: AppSpacing.space16),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.space8,
                      ),
                      child: Text(
                        translations.legalNote,
                        textAlign: TextAlign.center,
                        style: TextTheme.of(context).bodySmall
                            ?.copyWith(color: colors.inkSecondary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
