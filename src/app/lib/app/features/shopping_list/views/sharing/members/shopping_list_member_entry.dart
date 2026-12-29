import 'package:material_ui/material_ui.dart';

import '../../../../../../i18n/strings.g.dart';
import '../../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../../ui_kit/components/people/person_circle.dart';
import '../../../../../ui_kit/components/round_icon_button.dart';
import '../../../../../ui_kit/foundations/app_symbols.dart';
import '../../../models/sharing/members/membership_change.dart';
import '../../../models/sharing/members/shopping_list_member.dart';
import 'shopping_list_member_color.dart';
import 'shopping_list_member_name.dart';

/// Large text needs the width the buttons take next to it.
const double _stackedButtonsTextScale = 1.5;

class ShoppingListMemberEntry extends StatelessWidget {
  const ShoppingListMemberEntry({
    required this.member,
    required this.canChange,
    required this.canOffer,
    required this.onChange,
    super.key,
  });

  final ShoppingListMember member;

  /// Without it the buttons are disabled.
  final bool canChange;

  /// Whether the list is not on offer to anyone yet.
  final bool canOffer;

  /// `null` hides the buttons.
  final ValueChanged<MembershipChange>? onChange;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList.sharing.members;
    final name = shoppingListMemberName(context.t, member.name);
    final onChange = this.onChange;
    RoundIconButton button(
      IconData icon,
      String tooltip,
      MembershipChange change,
    ) => RoundIconButton(
      variant: RoundIconButtonVariant.plain,
      icon: icon,
      tooltip: tooltip,
      onPressed: canChange ? () => onChange!(change) : null,
    );
    final buttons = onChange == null
        ? null
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (member.isOwnershipOffered)
                button(
                  Symbols.undo_rounded,
                  translations.withdrawOffer(name: name),
                  const WithdrawOwnershipOffer(),
                )
              else if (canOffer)
                button(
                  Symbols.swap_horiz_rounded,
                  translations.offer(name: name),
                  OfferOwnership(memberId: member.id, name: member.name),
                ),
              button(
                Symbols.person_remove_rounded,
                translations.remove(name: name),
                RemoveMember(memberId: member.id, name: member.name),
              ),
            ],
          );
    final hasButtonsBelow =
        buttons != null &&
        MediaQuery.textScalerOf(context).scale(1) >= _stackedButtonsTextScale;
    final entry = ListEntry(
      variant: ListEntryVariant.menuWithFullSubtitle,
      leading: PersonCircle(
        name: member.name,
        color: shoppingListMemberColor(member),
      ),
      title: name,
      subtitle: switch ((member.isOwn, member.isOwner)) {
        (true, true) => translations.ownOwner,
        (true, false) => translations.own,
        (false, true) => translations.owner,
        (false, false) when member.isOwnershipOffered =>
          translations.offeredToMember,
        (false, false) => null,
      },
      trailing: hasButtonsBelow ? null : buttons,
    );
    return hasButtonsBelow
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [entry, buttons],
          )
        : entry;
  }
}
