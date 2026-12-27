import 'package:material_ui/material_ui.dart';

import '../../../../../../i18n/strings.g.dart';
import '../../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../../ui_kit/components/lists/section_label.dart';
import '../../../../../ui_kit/components/notices/inline_notice.dart';
import '../../../../../ui_kit/components/people/person_circle.dart';
import '../../../../../ui_kit/components/round_icon_button.dart';
import '../../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../../ui_kit/foundations/app_person_colors.dart';
import '../../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../../ui_kit/foundations/app_symbols.dart';
import '../../../models/sharing/members/shopping_list_member.dart';
import 'shopping_list_member_name.dart';

/// The members of a list and what the own person may do about them.
class MembersView extends StatelessWidget {
  const MembersView({
    required this.members,
    required this.canChange,
    required this.onInvite,
    required this.onRemoveMember,
    required this.onEndSharing,
    required this.onLeave,
    required this.onDeleteList,
    super.key,
  });

  final List<ShoppingListMember> members;

  /// Whether there is a network, which every action needs except deleting the
  /// list: that is a sync command and no request.
  final bool canChange;
  final VoidCallback onInvite;
  final ValueChanged<ShoppingListMember> onRemoveMember;
  final VoidCallback onEndSharing;
  final VoidCallback onLeave;
  final VoidCallback onDeleteList;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList.sharing.members;
    final ownMember = members.where((member) => member.isOwn).firstOrNull;
    final isOwner = ownMember?.isOwner ?? false;
    final hasOthers = members.any((member) => !member.isOwn);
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
          for (final member in [
            ...members.where((member) => member.isOwner),
            ...members.where((member) => !member.isOwner),
          ])
            _MemberEntry(
              member: member,
              canRemove: canChange,
              onRemove: isOwner && !member.isOwn
                  ? () => onRemoveMember(member)
                  : null,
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
              onTap: onEndSharing,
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
              onTap: onLeave,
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

class _MemberEntry extends StatelessWidget {
  const _MemberEntry({
    required this.member,
    required this.canRemove,
    required this.onRemove,
  });

  final ShoppingListMember member;
  final bool canRemove;

  /// `null` hides the button.
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList.sharing.members;
    final name = shoppingListMemberName(context.t, member);
    final onRemove = this.onRemove;
    return ListEntry(
      variant: ListEntryVariant.menuWithFullSubtitle,
      leading: PersonCircle(
        name: member.name,
        color: switch (member.colorIndex) {
          final index? => PersonColor.at(index),
          null => null,
        },
      ),
      title: name,
      subtitle: switch ((member.isOwn, member.isOwner)) {
        (true, true) => translations.ownOwner,
        (true, false) => translations.own,
        (false, true) => translations.owner,
        (false, false) => null,
      },
      trailing: onRemove == null
          ? null
          : RoundIconButton(
              variant: RoundIconButtonVariant.plain,
              icon: Symbols.person_remove_rounded,
              tooltip: translations.remove(name: name),
              onPressed: canRemove ? onRemove : null,
            ),
    );
  }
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
