import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../core/network/network_available_provider.dart';
import '../../../../ui_kit/components/round_icon_button.dart';
import '../../../../ui_kit/components/text_badge.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../../home/widgets/home_header.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../../providers/screen/shopping_list_screen_state_provider.dart';
import '../../providers/sharing/members/shopping_list_members_provider.dart';
import '../../views/screen/shopping_list_header_content.dart';
import '../../views/sharing/members/shopping_list_member_circles.dart';
import '../dialogs/shopping_list_dialogs.dart';
import '../sharing/members/members_sheet.dart';
import '../sheets/open_shopping_list_menu.dart';
import '../sheets/open_shopping_list_switcher.dart';
import '../sheets/shopping_list_overlays.dart';

class ShoppingListHeader extends ConsumerWidget {
  const ShoppingListHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final translations = context.t;
    final state = ref.watch(shoppingListScreenStateProvider);
    final (:title, :canOpenSwitcher) = shoppingListHeaderContent(
      translations,
      state,
    );
    final opened = state is ShoppingListScreenOpened ? state : null;
    final members = opened != null && opened.isShared
        ? ref.watch(shoppingListMembersProvider(opened.listId)).value
        : null;
    final isOwnershipOffered =
        members?.any((member) => member.isOwn && member.isOwnershipOffered) ??
        false;
    final showsOfflineBadge =
        opened != null && !ref.watch(networkAvailableProvider);
    void openMembers() =>
        unawaited(openMembersSheet(context, ref, listId: opened!.listId));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        HomeHeader(
          title: title,
          onTitleTap: canOpenSwitcher
              ? () => unawaited(openShoppingListSwitcher(context, ref))
              : null,
          titleTapHint: canOpenSwitcher
              ? translations.shoppingList.lists.switchHint
              : null,
          onTitleLongPress: opened != null
              ? () => unawaited(
                  openRenameShoppingListDialog(
                    context,
                    ref,
                    listId: opened.listId,
                    currentName: opened.name,
                    routeSettings: shoppingListOverlaySettings,
                  ),
                )
              : null,
          titleLongPressLabel: opened != null
              ? translations.shoppingList.menu.rename
              : null,
          titleAccessory: opened == null || members == null
              ? null
              : ShoppingListMemberCircles(
                  members: members,
                  onMembersTap: openMembers,
                ),
          trailing: RoundIconButton(
            icon: Symbols.more_horiz_rounded,
            tooltip: translations.shoppingList.menu.tooltip,
            onPressed: () => unawaited(openShoppingListMenu(context, ref)),
          ),
        ),
        if (isOwnershipOffered || showsOfflineBadge)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: AppSpacing.screenMargin,
              end: AppSpacing.screenMargin,
              bottom: AppSpacing.space8,
            ),
            child: Wrap(
              spacing: AppSpacing.space8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (isOwnershipOffered)
                  TextBadge(
                    icon: Symbols.swap_horiz_rounded,
                    label:
                        translations.shoppingList.sharing.members.offeredToYou,
                    onTap: openMembers,
                  ),
                if (showsOfflineBadge)
                  TextBadge(
                    icon: Symbols.cloud_off_rounded,
                    label: translations.shoppingList.offline,
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
