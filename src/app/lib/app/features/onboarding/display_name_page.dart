import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/display_name_step.dart';

@RoutePage()
class DisplayNamePage extends StatelessWidget {
  const DisplayNamePage({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(body: DisplayNameStep());
}
