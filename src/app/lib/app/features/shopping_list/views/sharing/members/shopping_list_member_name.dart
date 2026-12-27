import '../../../../../../i18n/strings.g.dart';
import '../../../models/sharing/members/shopping_list_member.dart';

String shoppingListMemberName(
  Translations translations,
  ShoppingListMember member,
) => member.name.trim().isEmpty
    ? translations.shoppingList.sharing.members.unnamed
    : member.name;
