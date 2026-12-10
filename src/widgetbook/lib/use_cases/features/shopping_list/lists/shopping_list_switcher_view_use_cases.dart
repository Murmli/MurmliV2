import 'package:app/app/features/shopping_list/models/lists/vanished_shopping_list.dart';
import 'package:app/app/features/shopping_list/views/lists/shopping_list_switcher_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/list_switcher_demo.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_list_choices.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Lists',
  type: ShoppingListSwitcherView,
  path: '[Features]/Shopping list/Lists',
)
Widget listsShoppingListSwitcherView(BuildContext context) =>
    ListSwitcherDemo(initialChoices: sampleListChoices(fiveSampleLists()));

@widgetbook.UseCase(
  name: 'Vanished list',
  type: ShoppingListSwitcherView,
  path: '[Features]/Shopping list/Lists',
)
Widget vanishedListShoppingListSwitcherView(BuildContext context) =>
    ListSwitcherDemo(
      initialChoices: sampleListChoices(fiveSampleLists(), openedIndex: null),
      vanished: const VanishedShoppingList(
        listId: 'sample-list-vanished',
        listName: 'Grillabend bei Anna',
      ),
    );

@widgetbook.UseCase(
  name: 'Limit reached',
  type: ShoppingListSwitcherView,
  path: '[Features]/Shopping list/Lists',
)
Widget limitReachedShoppingListSwitcherView(BuildContext context) =>
    ListSwitcherDemo(initialChoices: sampleListChoices(limitSampleLists()));

@widgetbook.UseCase(
  name: 'No lists',
  type: ShoppingListSwitcherView,
  path: '[Features]/Shopping list/Lists',
)
Widget noListsShoppingListSwitcherView(BuildContext context) =>
    ListSwitcherDemo(initialChoices: sampleListChoices([], openedIndex: null));

@widgetbook.UseCase(
  name: 'Many lists',
  type: ShoppingListSwitcherView,
  path: '[Features]/Shopping list/Lists',
)
Widget manyListsShoppingListSwitcherView(BuildContext context) =>
    ListSwitcherDemo(initialChoices: sampleListChoices(manySampleLists()));
