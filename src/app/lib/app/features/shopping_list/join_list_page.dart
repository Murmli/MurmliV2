import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import 'widgets/sharing/join_list_screen.dart';

@RoutePage()
class JoinListPage extends StatelessWidget {
  const JoinListPage({super.key});

  @override
  Widget build(BuildContext context) => const JoinListScreen();
}
