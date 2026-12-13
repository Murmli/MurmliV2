import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/router/app_router.dart';
import '../../../../ui_kit/components/icon_tile.dart';
import '../../../../ui_kit/components/lists/card_group.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';

class AccountCard extends StatelessWidget {
  const AccountCard({super.key});

  @override
  Widget build(BuildContext context) {
    final translations = context.t.settings.account;
    return CardGroup(
      children: [
        ListEntry(
          leading: const IconTile(
            icon: Symbols.person_rounded,
            tone: IconTileTone.neutral,
            shape: IconTileShape.circle,
          ),
          title: translations.cardTitle,
          subtitle: translations.cardSubtitle,
          trailing: const Icon(Symbols.chevron_right_rounded),
          onTap: () => unawaited(context.router.push(const AccountRoute())),
        ),
      ],
    );
  }
}
