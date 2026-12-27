import '../../../../../ui_kit/foundations/app_person_colors.dart';
import '../../../models/sharing/members/shopping_list_member.dart';

/// `null` for the own person, whose circle is neutral.
PersonColor? shoppingListMemberColor(ShoppingListMember member) =>
    switch (member.colorIndex) {
      final index? => PersonColor.at(index),
      null => null,
    };
