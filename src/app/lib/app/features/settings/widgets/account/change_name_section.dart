import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/lists/card_group.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/components/text_badge.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';

class ChangeNameSection extends StatelessWidget {
  const ChangeNameSection({super.key});

  @override
  Widget build(BuildContext context) {
    final translations = context.t.settings.account;
    return CardGroup(
      children: [
        ListEntry(
          icon: Symbols.badge_rounded,
          title: translations.changeName,
          isEnabled: false,
          trailing: ExcludeSemantics(
            child: TextBadge(label: translations.comingSoon),
          ),
          semanticsValue: translations.comingSoonHint,
        ),
      ],
    );
  }
}
