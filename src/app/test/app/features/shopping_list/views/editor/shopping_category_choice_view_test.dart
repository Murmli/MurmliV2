import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/editor/shopping_category_choice_view.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

const _windowHeight = 600.0;

Future<List<MarketCategory>> _pumpChoice(
  WidgetTester tester, {
  required MarketCategory selected,
  List<MarketCategory> order = MarketCategory.values,
}) async {
  tester.view
    ..physicalSize = const Size(800, _windowHeight)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final chosen = <MarketCategory>[];
  await pumpView(
    tester,
    ShoppingCategoryChoiceView(
      order: order,
      selected: selected,
      onSelected: chosen.add,
    ),
  );
  await tester.pump();
  return chosen;
}

List<ListEntry> _entries(WidgetTester tester) => tester
    .widgetList<ListEntry>(find.byType(ListEntry, skipOffstage: false))
    .toList();

void main() {
  group('ShoppingCategoryChoiceView rows', () {
    testWidgets('lists all categories in the given order', (tester) async {
      final reversed = MarketCategory.values.reversed.toList();
      await _pumpChoice(
        tester,
        selected: MarketCategory.vegetables,
        order: reversed,
      );

      expect(_entries(tester).map((entry) => entry.title).toList(), [
        'Verschiedenes',
        'Tiefkühlkost',
        'Tiernahrung',
        'Körperpflege',
        'Haushaltswaren',
        'Getränke',
        'Süßigkeiten',
        'Snacks',
        'Nüsse',
        'Müsli & Cornflakes',
        'Backen & Kochen',
        'Essige & Öle',
        'Gewürze',
        'Brühen & Saucen',
        'Konserven',
        'Pasta, Reis & Getreide',
        'Fleisch & Fisch',
        'Milchprodukte',
        'Kühlregal',
        'Bäckerei',
        'Früchte',
        'Gemüse',
      ]);
    });

    testWidgets('marks only the selected category', (tester) async {
      await _pumpChoice(tester, selected: MarketCategory.dairy);

      final selectedEntries = _entries(tester)
          .where((entry) => entry.isSelected)
          .toList();
      expect(selectedEntries.single.title, 'Milchprodukte');
      final selectionMarks = find
          .byIcon(Symbols.check_rounded)
          .evaluate()
          .where(
            (icon) =>
                icon.findAncestorWidgetOfExactType<CategoryTile>() == null,
          );
      expect(selectionMarks, hasLength(1));
    });

    testWidgets('reports the tapped category once', (tester) async {
      final chosen = await _pumpChoice(
        tester,
        selected: MarketCategory.vegetables,
      );

      await tester.tap(find.text('Früchte'));

      expect(chosen, [MarketCategory.fruits]);
    });
  });

  group('ShoppingCategoryChoiceView scrolling', () {
    testWidgets('shows the last category of the order on opening', (
      tester,
    ) async {
      await _pumpChoice(tester, selected: MarketCategory.miscellaneous);

      final rowRect = tester.getRect(find.text('Verschiedenes'));
      expect(rowRect.top, greaterThanOrEqualTo(0));
      expect(rowRect.bottom, lessThanOrEqualTo(_windowHeight));
    });

    testWidgets('wraps a long category name without cutting it', (
      tester,
    ) async {
      tester.view
        ..physicalSize = const Size(320, _windowHeight)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await pumpView(
        tester,
        ShoppingCategoryChoiceView(
          order: MarketCategory.values,
          selected: MarketCategory.grainsAndPasta,
          onSelected: (_) {},
        ),
      );
      await tester.pump();

      expect(find.text('Pasta, Reis & Getreide'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
