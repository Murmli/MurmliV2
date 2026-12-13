import 'package:app/app/features/onboarding/views/feature_card.dart';
import 'package:app/app/features/onboarding/views/onboarding_step_layout.dart';
import 'package:app/app/features/onboarding/views/sign_in_step_view.dart';
import 'package:app/app/features/onboarding/views/welcome_step_view.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: OnboardingStepLayout,
  path: '[Features]/Onboarding',
)
Widget defaultOnboardingStepLayout(BuildContext context) =>
    OnboardingStepLayout(
      content: const FeatureCard(),
      pinnedBottom: FilledButton(
        onPressed: () {},
        child: Text(context.t.onboarding.getStarted),
      ),
    );

@widgetbook.UseCase(
  name: 'Default',
  type: WelcomeStepView,
  path: '[Features]/Onboarding',
)
Widget defaultWelcomeStepView(BuildContext context) =>
    WelcomeStepView(onContinue: () {});

@widgetbook.UseCase(
  name: 'Default',
  type: SignInStepView,
  path: '[Features]/Onboarding',
)
Widget defaultSignInStepView(BuildContext context) => SignInStepView(
  onBack: () {},
  signInOptions: OutlinedButton(
    onPressed: () {},
    child: Text(context.t.onboarding.continueWithGoogle),
  ),
  crashReportingSwitch: const _CompactCrashReportingSwitch(),
);

class _CompactCrashReportingSwitch extends StatefulWidget {
  const _CompactCrashReportingSwitch();

  @override
  State<_CompactCrashReportingSwitch> createState() =>
      _CompactCrashReportingSwitchState();
}

class _CompactCrashReportingSwitchState
    extends State<_CompactCrashReportingSwitch> {
  bool _isEnabled = true;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsetsDirectional.zero,
    title: Text(
      context.t.settings.crashReporting.send,
      style: TextTheme.of(context).bodyLarge,
    ),
    value: _isEnabled,
    onChanged: (isEnabled) => setState(() => _isEnabled = isEnabled),
  );
}
