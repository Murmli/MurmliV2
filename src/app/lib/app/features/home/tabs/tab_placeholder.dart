import 'package:material_ui/material_ui.dart';

import '../../../../i18n/strings.g.dart';
import '../../../ui_kit/components/status_message.dart';
import '../home_tab.dart';

class TabPlaceholder extends StatelessWidget {
  const TabPlaceholder({required this.tab, super.key});

  final HomeTab tab;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    return StatusMessage(
      icon: tab.icon,
      title: tab.title(translations),
      hint: tab.teaser(translations),
      badgeLabel: translations.home.comingSoon,
    );
  }
}
