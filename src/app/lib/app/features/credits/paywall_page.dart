import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/subscription/paywall_screen.dart';

@RoutePage()
class PaywallPage extends StatelessWidget {
  const PaywallPage({super.key});

  @override
  Widget build(BuildContext context) => const PaywallScreen();
}
