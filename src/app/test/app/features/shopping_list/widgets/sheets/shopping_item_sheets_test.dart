import 'dart:convert';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/database/app_database_provider.dart';
import 'package:app/app/features/shopping_list/providers/items/shopping_items_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final shoppingList = AppLocale.de.buildSync().shoppingList;

  Future<String> joghurtId(
    WidgetTester tester,
    ProviderContainer container,
  ) async {
    final listId = container.read(openedShoppingListProvider).listId!;
    final items = await tester.runAsync(
      () => container.read(shoppingItemsProvider(listId).future),
    );
    return items!.singleWhere((item) => item.name == 'Joghurt').id;
  }

  Future<void> syncToTwoLitersOfDairy(
    WidgetTester tester,
    ProviderContainer container,
    String itemId,
  ) async {
    final database = container.read(appDatabaseProvider);
    await tester.runAsync(
      () =>
          (database.update(
            database.shoppingListItems,
          )..where((item) => item.id.equals(itemId))).write(
            const ShoppingListItemsCompanion(
              quantity: Value(2),
              unit: Value('liter'),
              category: Value('dairy'),
            ),
          ),
    );
    await tester.pumpAndSettle();
  }

  Future<ShoppingListItemRow> readRow(
    WidgetTester tester,
    ProviderContainer container,
    String itemId,
  ) async {
    final database = container.read(appDatabaseProvider);
    final row = await tester.runAsync(
      () => (database.select(
        database.shoppingListItems,
      )..where((item) => item.id.equals(itemId))).getSingle(),
    );
    return row!;
  }

  Future<List<Map<String, Object?>>> readSetFields(
    WidgetTester tester,
    ProviderContainer container,
    String itemId,
  ) async {
    final database = container.read(appDatabaseProvider);
    final commands = await tester.runAsync(
      () => (database.select(
        database.syncCommands,
      )..where((command) => command.recordId.equals(itemId))).get(),
    );
    return [
      for (final command in commands!)
        if (command.kind == 'setFields')
          jsonDecode(command.fields!) as Map<String, Object?>,
    ];
  }

  Finder editorTextField(int index) => find
      .descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      )
      .at(index);

  Future<void> renameInEditorAndSave(WidgetTester tester) async {
    await tester.enterText(editorTextField(0), 'Joghurt natur');
    await tester.pump();
    await tester.tap(
      find.widgetWithText(FilledButton, shoppingList.editor.save),
    );
    await settleShoppingWrite(tester);
  }

  Future<void> expectOnlyTheNameWasSent(
    WidgetTester tester,
    ProviderContainer container,
    String itemId,
  ) async {
    final row = await readRow(tester, container, itemId);
    expect(row.name, 'Joghurt natur');
    expect(row.quantity, 2);
    expect(row.unit, 'liter');
    expect(row.category, 'dairy');
    expect(await readSetFields(tester, container, itemId), [
      {'name': 'Joghurt natur'},
    ]);
  }

  group('openShoppingItemEditor', () {
    testWidgets('a sync change of untouched groups while the editor is open '
        'survives saving a new name', (tester) async {
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [],
      );
      final itemId = await joghurtId(tester, container);
      await openShoppingItemEditorFromList(tester, 'Joghurt');

      await syncToTwoLitersOfDairy(tester, container, itemId);
      await renameInEditorAndSave(tester);

      expect(find.text(shoppingList.editor.title), findsNothing);
      await expectOnlyTheNameWasSent(tester, container, itemId);
    });

    testWidgets('a sync change while the item menu is open shows in the '
        'editor and survives saving a new name', (tester) async {
      final container = await openShoppingListTabWithItems(
        tester,
        openNames: ['Joghurt'],
        checkedNames: [],
      );
      final itemId = await joghurtId(tester, container);
      await tester.tap(find.text('Joghurt'));
      await tester.pumpAndSettle();

      await syncToTwoLitersOfDairy(tester, container, itemId);
      await tester.tap(find.text(shoppingList.item.edit));
      await tester.pumpAndSettle();

      expect(
        tester.widget<TextField>(editorTextField(1)).controller!.text,
        '2',
      );

      await renameInEditorAndSave(tester);

      await expectOnlyTheNameWasSent(tester, container, itemId);
    });
  });
}
