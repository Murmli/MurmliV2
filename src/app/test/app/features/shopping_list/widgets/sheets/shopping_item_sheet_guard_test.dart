import 'package:app/app/features/shopping_list/providers/items/shopping_item_repository_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_items_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final shoppingList = AppLocale.de.buildSync().shoppingList;

  Future<void> deleteStoredItem(
    WidgetTester tester,
    ProviderContainer container,
    String name,
  ) async {
    final listId = container.read(openedShoppingListProvider).listId!;
    await tester.runAsync(() async {
      final items = await container.read(shoppingItemsProvider(listId).future);
      await container.read(shoppingItemRepositoryProvider).deleteItems([
        items.singleWhere((item) => item.name == name).id,
      ]);
    });
    await tester.pumpAndSettle();
  }

  Future<ProviderContainer> openListWithJoghurt(WidgetTester tester) =>
      openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt', 'Brot'],
        checkedNames: [],
      );

  group('ShoppingItemSheetGuard', () {
    testWidgets('closes the item menu without a message when its item is '
        'deleted elsewhere', (tester) async {
      final container = await openListWithJoghurt(tester);
      await tester.tap(find.text('Joghurt'));
      await tester.pumpAndSettle();
      expect(find.text(shoppingList.item.edit), findsOneWidget);

      await deleteStoredItem(tester, container, 'Joghurt');

      expect(find.text(shoppingList.item.edit), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Brot'), findsOneWidget);
    });

    testWidgets('closes the editor without a message when its item is '
        'deleted elsewhere', (tester) async {
      final container = await openListWithJoghurt(tester);
      await openShoppingItemEditorFromList(tester, 'Joghurt');
      expect(find.text(shoppingList.editor.title), findsOneWidget);

      await deleteStoredItem(tester, container, 'Joghurt');

      expect(find.text(shoppingList.editor.title), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('keeps the category sheet open and closes the editor below '
        'once it is gone', (tester) async {
      final container = await openListWithJoghurt(tester);
      await openShoppingItemEditorFromList(tester, 'Joghurt');
      await openCategorySheetFromEditor(tester);

      await deleteStoredItem(tester, container, 'Joghurt');

      expect(find.text(shoppingList.editor.categorySheetTitle), findsOneWidget);
      expect(find.text(shoppingList.editor.title), findsOneWidget);

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.text(shoppingList.editor.categorySheetTitle), findsNothing);
      expect(find.text(shoppingList.editor.title), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });
  });
}
