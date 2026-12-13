import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/recipe_link.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/views/menus/shopping_item_menu_view.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../../helpers/pump/pump_view.dart';

ShoppingItem _item({
  String name = 'Milch',
  double? quantity,
  String? unitKey,
  bool checked = false,
  RecipeLink? recipeLink,
}) => ShoppingItem(
  id: 'item',
  listId: 'list',
  name: name,
  quantity: quantity,
  unitKey: unitKey,
  category: MarketCategory.dairy,
  checked: checked,
  language: 'de',
  createdAt: DateTime.utc(2026),
  changedAt: DateTime.utc(2026),
  changedBy: null,
  recipeLink: recipeLink,
);

class _Calls {
  int edited = 0;
  int categoryChanges = 0;
  int deleted = 0;
}

Future<_Calls> _pumpMenu(WidgetTester tester, ShoppingItem item) async {
  final calls = _Calls();
  await pumpView(
    tester,
    ShoppingItemMenuView(
      item: item,
      onEdit: () => calls.edited++,
      onChangeCategory: () => calls.categoryChanges++,
      onDelete: () => calls.deleted++,
    ),
  );
  return calls;
}

void main() {
  group('ShoppingItemMenuView header', () {
    testWidgets('shows name and quantity of an item with a quantity', (
      tester,
    ) async {
      await _pumpMenu(tester, _item(quantity: 1.5, unitKey: 'liter'));

      expect(find.text('Milch · 1,5 l'), findsOneWidget);
    });

    testWidgets('shows only the name of an item without a quantity', (
      tester,
    ) async {
      await _pumpMenu(tester, _item());

      expect(find.text('Milch'), findsOneWidget);
      expect(find.textContaining('·'), findsNothing);
    });

    testWidgets('gives the screen reader the complete stored name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final name = 'a' * 256;
      await _pumpMenu(tester, _item(name: name));

      expect(
        tester.getSemantics(find.text(name)),
        isSemantics(label: name, isHeader: true),
      );
      handle.dispose();
    });
  });

  group('ShoppingItemMenuView entries', () {
    testWidgets('offers the recipe entry only for a recipe item', (
      tester,
    ) async {
      await _pumpMenu(tester, _item());
      expect(find.text('Rezept anzeigen'), findsNothing);

      await _pumpMenu(
        tester,
        _item(
          recipeLink: const RecipeLink(
            recipeId: 'recipe',
            recipeName: 'Pfannkuchen',
          ),
        ),
      );

      expect(find.text('Rezept anzeigen'), findsOneWidget);
      expect(find.text('Pfannkuchen'), findsOneWidget);
    });

    testWidgets('the placeholder is announced as coming soon and a tap '
        'triggers no callback', (tester) async {
      final handle = tester.ensureSemantics();
      final calls = await _pumpMenu(tester, _item());

      expect(
        tester.getSemantics(find.text('Alternative finden')),
        isSemantics(label: 'Alternative finden', value: 'bald verfügbar'),
      );
      await tester.tap(find.text('Alternative finden'));
      await tester.pump();

      expect((calls.edited, calls.categoryChanges, calls.deleted), (0, 0, 0));
      handle.dispose();
    });

    testWidgets('edit calls only its own callback once', (tester) async {
      final calls = await _pumpMenu(tester, _item());

      await tester.tap(find.text('Bearbeiten'));

      expect((calls.edited, calls.categoryChanges, calls.deleted), (1, 0, 0));
    });

    testWidgets('change category follows edit and calls only its own callback '
        'once', (tester) async {
      final calls = await _pumpMenu(tester, _item());

      expect(
        tester.getTopLeft(find.text('Kategorie ändern')).dy,
        greaterThan(tester.getTopLeft(find.text('Bearbeiten')).dy),
      );
      await tester.tap(find.text('Kategorie ändern'));

      expect((calls.edited, calls.categoryChanges, calls.deleted), (0, 1, 0));
    });

    testWidgets('delete is neutral because deleting offers undo', (
      tester,
    ) async {
      await _pumpMenu(tester, _item());

      expect(
        tester
            .widget<ListEntry>(find.widgetWithText(ListEntry, 'Löschen'))
            .isDestructive,
        isFalse,
      );
    });

    for (final checked in [false, true]) {
      testWidgets('delete calls only its own callback once for '
          '${checked ? 'a checked' : 'an open'} item', (tester) async {
        final calls = await _pumpMenu(tester, _item(checked: checked));

        await tester.tap(find.text('Löschen'));

        expect((calls.edited, calls.categoryChanges, calls.deleted), (0, 0, 1));
      });
    }
  });
}
