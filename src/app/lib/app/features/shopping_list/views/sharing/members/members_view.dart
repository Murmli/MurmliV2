import 'package:material_ui/material_ui.dart';

import '../../../../../../i18n/strings.g.dart';
import '../../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../../ui_kit/components/lists/section_label.dart';
import '../../../../../ui_kit/components/notices/inline_notice.dart';
import '../../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../../ui_kit/foundations/app_symbols.dart';
import '../../../models/sharing/members/membership_change.dart';
import '../../../models/sharing/members/shopping_list_member.dart';
import 'shopping_list_member_entry.dart';
import 'shopping_list_member_name.dart';

class MembersView extends StatelessWidget {
  const MembersView({
    required this.members,
    required this.canChange,
    required this.onInvite,
    required this.onChange,
    required this.onDeleteList,
    super.key,
  });

  final List<ShoppingListMember> members;

  /// Whether there is a network, which every action needs except deleting the
  /// list: that is a sync command and no request.
  final bool canChange;
  final VoidCallback onInvite;
  final ValueChanged<MembershipChange> onChange;
  final VoidCallback onDeleteList;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList.sharing.members;
    final ownMember = members.where((member) => member.isOwn).firstOrNull;
    final isOwner = ownMember?.isOwner ?? false;
    final owner = members.where((member) => member.isOwner).firstOrNull;
    final hasOthers = members.any((member) => !member.isOwn);
    final canOffer = !members.any((member) => member.isOwnershipOffered);
    return BottomSheetFrame(
      title: translations.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!canChange)
            _NoticePadding(
              child: InlineNotice(
                tone: InlineNoticeTone.info,
                icon: Symbols.cloud_off_rounded,
                title: translations.offline.title,
                message: translations.offline.hint,
              ),
            ),
          if (owner != null && (ownMember?.isOwnershipOffered ?? false)) ...[
            _NoticePadding(
              child: InlineNotice(
                tone: InlineNoticeTone.info,
                icon: Symbols.swap_horiz_rounded,
                title: translations.offerNotice.title(
                  name: shoppingListMemberName(context.t, owner.name),
                ),
                message: translations.offerNotice.message(
                  name: shoppingListMemberName(context.t, owner.name),
                ),
                isLiveRegion: true,
              ),
            ),
            _ActionEntry(
              icon: Symbols.check_rounded,
              title: translations.acceptOffer,
              isEnabled: canChange,
              onTap: () => onChange(const AcceptOwnershipOffer()),
            ),
            _ActionEntry(
              icon: Symbols.close_rounded,
              title: translations.declineOffer,
              isEnabled: canChange,
              onTap: () => onChange(const DeclineOwnershipOffer()),
            ),
          ],
          for (final member in [
            ?owner,
            ...members.where((member) => !member.isOwner),
          ])
            ShoppingListMemberEntry(
              member: member,
              canChange: canChange,
              canOffer: canOffer,
              onChange: isOwner && !member.isOwn ? onChange : null,
            ),
          if (ownMember != null && !hasOthers)
            _NoticePadding(
              child: InlineNotice(
                tone: InlineNoticeTone.info,
                icon: Symbols.person_rounded,
                title: translations.alone,
                isLiveRegion: true,
              ),
            ),
          if (isOwner)
            _ActionEntry(
              icon: Symbols.person_add_rounded,
              title: translations.invite,
              isEnabled: canChange,
              onTap: onInvite,
            ),
          if (ownMember != null)
            SectionLabel(
              text: context.t.shoppingList.menu.sectionList,
              hasDivider: true,
            ),
          if (isOwner && hasOthers)
            _ActionEntry(
              icon: Symbols.group_off_rounded,
              title: translations.endSharing,
              isEnabled: canChange,
              onTap: () => onChange(const EndSharing()),
            ),
          if (isOwner)
            _ActionEntry(
              icon: Symbols.delete_rounded,
              title: context.t.shoppingList.menu.deleteList,
              isDestructive: true,
              isEnabled: true,
              onTap: onDeleteList,
            )
          else if (ownMember != null)
            _ActionEntry(
              icon: Symbols.logout_rounded,
              title: translations.leave,
              isEnabled: canChange,
              onTap: () => onChange(const LeaveList()),
            ),
        ],
      ),
    );
  }
}

class _NoticePadding extends StatelessWidget {
  const _NoticePadding({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.symmetric(vertical: AppSpacing.space8),
    child: child,
  );
}

class _ActionEntry extends StatelessWidget {
  const _ActionEntry({
    required this.icon,
    required this.title,
    required this.isEnabled,
    required this.onTap,
    this.isDestructive = false,
  });

  final IconData icon;
  final String title;
  final bool isEnabled;
  final VoidCallback onTap;
  final bool isDestructive;

  @override
  Widget build(BuildContext context) => ListEntry(
    variant: ListEntryVariant.menu,
    icon: icon,
    title: title,
    isDestructive: isDestructive,
    isEnabled: isEnabled,
    onTap: isEnabled ? onTap : null,
  );
}
