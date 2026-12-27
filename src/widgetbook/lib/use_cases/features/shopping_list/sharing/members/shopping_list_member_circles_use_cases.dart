import 'package:app/app/features/shopping_list/views/sharing/members/shopping_list_member_circles.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_members.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ShoppingListMemberCircles,
  path: '[Features]/Shopping list/Sharing/Members',
)
Widget defaultShoppingListMemberCircles(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: ShoppingListMemberCircles(
      members: sampleMembers(
        context.knobs.int.slider(
          label: 'Members',
          initialValue: 3,
          min: 2,
          max: maxSampleMemberCount,
        ),
      ),
    ),
  ),
);
