import 'package:app/app/features/shopping_list/views/sharing/members/shopping_list_member_entry.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_members.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingListMemberEntry,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget defaultShoppingListMemberEntry(BuildContext context) {
  final isOwnershipOffered = context.knobs.boolean(label: 'Ownership offered');
  final hasButtons = context.knobs.boolean(
    label: 'Buttons',
    initialValue: true,
  );
  return Center(
    child: Padding(
      padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
      child: Material(
        type: MaterialType.transparency,
        child: ShoppingListMemberEntry(
          member: sampleMembers(2, isOwnershipOffered: isOwnershipOffered).last,
          canChange: context.knobs.boolean(
            label: 'Network',
            initialValue: true,
          ),
          canOffer: !isOwnershipOffered,
          onChange: hasButtons ? (_) {} : null,
        ),
      ),
    ),
  );
}
