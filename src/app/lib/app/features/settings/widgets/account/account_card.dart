import 'dart:async';

import 'package:auto_route/auto_route.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/account_profile/known_account_profile_provider.dart';
import '../../../../core/router/app_router.dart';
import '../../../../ui_kit/components/icon_tile.dart';
import '../../../../ui_kit/components/lists/card_group.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';

class AccountCard extends ConsumerWidget {
  const AccountCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
          subtitle:
              ref.watch(knownAccountProfileProvider)?.displayName ??
              translations.cardSubtitleWithoutName,
          trailing: const Icon(Symbols.chevron_right_rounded),
          onTap: () => unawaited(context.router.push(const AccountRoute())),
        ),
      ],
    );
  }
}
