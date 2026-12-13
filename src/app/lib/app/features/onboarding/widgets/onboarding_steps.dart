import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../settings/widgets/crash_reporting_switch.dart';
import '../views/sign_in_step_view.dart';
import '../views/welcome_step_view.dart';
import 'sign_in_options.dart';

class OnboardingSteps extends HookWidget {
  const OnboardingSteps({super.key});

  @override
  Widget build(BuildContext context) {
    final isSignInStepShown = useState(false);
    final translations = context.t.onboarding;

    void showStep({required bool signIn, required String heading}) {
      isSignInStepShown.value = signIn;
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          heading,
          Directionality.of(context),
        ),
      );
    }

    if (!isSignInStepShown.value) {
      return WelcomeStepView(
        onContinue: () =>
            showStep(signIn: true, heading: translations.signInTitle),
      );
    }
    void showWelcomeStep() =>
        showStep(signIn: false, heading: translations.headline);
    return BackButtonListener(
      onBackButtonPressed: () async {
        showWelcomeStep();
        return true;
      },
      child: SignInStepView(
        onBack: showWelcomeStep,
        signInOptions: const SignInOptions(),
        crashReportingSwitch: const CrashReportingSwitch(
          variant: CrashReportingSwitchVariant.compact,
        ),
      ),
    );
  }
}
