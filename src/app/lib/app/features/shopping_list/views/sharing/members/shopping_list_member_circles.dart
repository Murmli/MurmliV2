import 'package:material_ui/material_ui.dart';

import '../../../../../../i18n/strings.g.dart';
import '../../../../../ui_kit/components/people/person_circle.dart';
import '../../../../../ui_kit/components/people/person_circle_row.dart';
import '../../../../../ui_kit/foundations/app_person_colors.dart';
import '../../../models/sharing/members/shopping_list_member.dart';
import 'shopping_list_member_name.dart';

/// The own person comes last, so the others keep their circles when space is
/// short.
class ShoppingListMemberCircles extends StatelessWidget {
  const ShoppingListMemberCircles({
    required this.members,
    this.onMembersTap,
    super.key,
  });

  final List<ShoppingListMember> members;
  final VoidCallback? onMembersTap;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final orderedMembers = [
      ...members.where((member) => !member.isOwn),
      ...members.where((member) => member.isOwn),
    ];
    return PersonCircleRow(
      semanticLabel: translations.shoppingList.sharing.members.summary(
        names: orderedMembers
            .map((member) => shoppingListMemberName(translations, member))
            .join(', '),
      ),
      onTap: onMembersTap,
      circles: [
        for (final member in orderedMembers)
          PersonCircle(
            name: member.name,
            color: switch (member.colorIndex) {
              final index? => PersonColor.at(index),
              null => null,
            },
          ),
      ],
    );
  }
}
