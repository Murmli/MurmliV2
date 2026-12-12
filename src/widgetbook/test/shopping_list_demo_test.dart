import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/items/shopping_item_row.dart';
import 'package:app/app/ui_kit/components/tiles/check_circle.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/package_asset_bundle.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:murmli_widgetbook/support/shopping_list/shopping_list_demo.dart';

final _items = [
  sampleShoppingItem(
    id: 'carrot',
    name: 'Karotte',
    category: MarketCategory.vegetables,
  ),
  sampleShoppingItem(
    id: 'yoghurt',
    name: 'Joghurt',
    category: MarketCategory.dairy,
  ),
  sampleShoppingItem(
    id: 'bread',
    name: 'Brot',
    category: MarketCategory.bakery,
    checked: true,
  ),
];

Widget _demo() => TranslationProvider(
  child: MaterialApp(
    theme: AppTheme.light,
    home: DefaultAssetBundle(
      bundle: PackageAssetBundle('app'),
      child: Scaffold(body: ShoppingListDemo(initialItems: _items)),
    ),
  ),
);

Finder _checkCircleOf(String name) => find.descendant(
  of: find.ancestor(
    of: find.text(name),
    matching: find.byType(ShoppingItemRow),
  ),
  matching: find.byType(CheckCircle),
);

Future<void> _send(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
  await tester.tap(find.byIcon(Symbols.arrow_upward_rounded));
  await tester.pump();
}

int _liveRegionCount(String label) => find.semantics
    .byLabel(label)
    .evaluate()
    .where((node) => isSemantics(isLiveRegion: true).matches(node, {}))
    .length;

void main() {
  group('ShoppingListDemo', () {
    testWidgets('a tap on an open item moves it to the checked section', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_demo());

      await tester.tap(_checkCircleOf('Karotte'));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Karotte wieder öffnen'), findsOneWidget);
      expect(find.text('Abgehakt · 2'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a tap on a checked item restores it to its category', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_demo());

      await tester.tap(_checkCircleOf('Brot'));
      await tester.pumpAndSettle();

      expect(find.bySemanticsLabel('Brot abhaken'), findsOneWidget);
      expect(find.text('Bäckerei · 1').hitTestable(), findsOneWidget);
      handle.dispose();
    });

    testWidgets('a swipe toward the line start removes the item', (
      tester,
    ) async {
      await tester.pumpWidget(_demo());

      await tester.drag(find.text('Karotte'), const Offset(-400, 0));
      await tester.pumpAndSettle();

      expect(find.text('Karotte'), findsNothing);
      expect(find.text('Joghurt'), findsOneWidget);
    });

    testWidgets('the checked header collapses and expands the section', (
      tester,
    ) async {
      await tester.pumpWidget(_demo());
      expect(find.text('Brot'), findsOneWidget);

      await tester.tap(find.text('Abgehakt · 1'));
      await tester.pumpAndSettle();
      expect(find.text('Brot'), findsNothing);

      await tester.tap(find.text('Abgehakt · 1'));
      await tester.pumpAndSettle();
      expect(find.text('Brot'), findsOneWidget);
    });

    testWidgets('a sent entry waits two seconds and becomes an item in '
        'Verschiedenes', (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(_demo());

      await _send(tester, '  Milch ');
      await tester.pump(const Duration(milliseconds: 600));

      expect(_liveRegionCount('„Milch“ wird verarbeitet'), 1);
      expect(find.textContaining('Verschiedenes'), findsNothing);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.text('Milch'), findsOneWidget);
      expect(find.text('Verschiedenes · 1').hitTestable(), findsOneWidget);
      expect(_liveRegionCount('„Milch“ wird verarbeitet'), 0);
      handle.dispose();
    });

    testWidgets('disposing the demo while an entry waits raises nothing', (
      tester,
    ) async {
      await tester.pumpWidget(_demo());
      await _send(tester, 'Milch');

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 3));

      expect(tester.takeException(), isNull);
    });
  });
}
