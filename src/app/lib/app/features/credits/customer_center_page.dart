import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/subscription/customer_center_screen.dart';

@RoutePage()
class CustomerCenterPage extends StatelessWidget {
  const CustomerCenterPage({super.key});

  @override
  Widget build(BuildContext context) => const CustomerCenterScreen();
}
