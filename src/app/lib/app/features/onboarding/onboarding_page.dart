import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/onboarding_steps.dart';

@RoutePage()
class OnboardingPage extends StatelessWidget {
  const OnboardingPage({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(body: OnboardingSteps());
}
