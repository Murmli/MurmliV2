import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/foundations/app_symbols.dart';

class StartTokensChip extends StatelessWidget {
  const StartTokensChip({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: Chip(
      avatar: const Icon(Symbols.adjust_rounded),
      label: Text(context.t.onboarding.startTokens),
    ),
  );
}
