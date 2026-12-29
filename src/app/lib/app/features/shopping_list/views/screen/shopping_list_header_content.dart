import '../../../../../i18n/strings.g.dart';
import '../../models/screen/shopping_list_screen_state.dart';
import '../lists/shopping_list_name.dart';

({String title, bool canOpenSwitcher}) shoppingListHeaderContent(
  Translations translations,
  ShoppingListScreenState state,
) => (
  title: switch (state) {
    ShoppingListScreenOpened(:final name) => shoppingListDisplayName(
      translations,
      name,
    ),
    ShoppingListScreenNoList() => translations.shoppingList.lists.headerTitle,
    _ => translations.home.tabs.shoppingList.title,
  },
  canOpenSwitcher: state is! ShoppingListScreenLoading,
);
