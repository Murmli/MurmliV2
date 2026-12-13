import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/order/shopping_category_order_row.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

Future<void> _pumpRow(
  WidgetTester tester, {
  MarketCategory category = MarketCategory.vegetables,
  int index = 0,
  int count = 22,
  VoidCallback? onMoveUp,
  VoidCallback? onMoveDown,
}) => pumpView(
  tester,
  ShoppingCategoryOrderRow(
    category: category,
    index: index,
    count: count,
    onMoveUp: onMoveUp,
    onMoveDown: onMoveDown,
  ),
);

IconButton _button(WidgetTester tester, String tooltip) => tester
    .widget<IconButton>(find.widgetWithIcon(IconButton, _iconOf(tooltip)));

IconData _iconOf(String tooltip) => tooltip.endsWith('oben')
    ? Symbols.keyboard_arrow_up_rounded
    : Symbols.keyboard_arrow_down_rounded;

void main() {
  group('ShoppingCategoryOrderRow', () {
    testWidgets('disables up at the first row and keeps down enabled', (
      tester,
    ) async {
      await _pumpRow(tester, onMoveDown: () {});

      expect(_button(tester, '„Gemüse“ nach oben').onPressed, isNull);
      expect(_button(tester, '„Gemüse“ nach unten').onPressed, isNotNull);
      expect(find.byTooltip('„Gemüse“ nach unten'), findsOneWidget);
    });

    testWidgets('disables down at the last row and reports up once', (
      tester,
    ) async {
      var movedUp = 0;
      await _pumpRow(
        tester,
        category: MarketCategory.miscellaneous,
        index: 21,
        onMoveUp: () => movedUp++,
      );

      expect(_button(tester, '„Verschiedenes“ nach unten').onPressed, isNull);
      await tester.tap(find.byIcon(Symbols.keyboard_arrow_up_rounded));

      expect(movedUp, 1);
    });

    testWidgets('reads name and position in German', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpRow(tester, onMoveDown: () {});

      expect(find.bySemanticsLabel('Gemüse, 1 von 22'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('reads name and position in English', (tester) async {
      await tester.runAsync(() => LocaleSettings.setLocale(AppLocale.en));
      addTearDown(() => LocaleSettings.setLocale(AppLocale.de));
      final handle = tester.ensureSemantics();
      await _pumpRow(tester, onMoveDown: () {});

      expect(find.bySemanticsLabel('Vegetables, 1 of 22'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('keeps the drag handle out of the semantics', (tester) async {
      await _pumpRow(tester, onMoveDown: () {});

      final exclusion = find.ancestor(
        of: find.byIcon(Symbols.drag_indicator_rounded),
        matching: find.byType(ExcludeSemantics),
      );
      expect(
        tester.widget<ExcludeSemantics>(exclusion.first).excluding,
        isTrue,
      );
    });

    testWidgets('wraps a long name to two lines at 320 px', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pumpRow(
        tester,
        category: MarketCategory.grainsAndPasta,
        index: 6,
        onMoveUp: () {},
        onMoveDown: () {},
      );

      expect(find.text('Pasta, Reis & Getreide'), findsOneWidget);
      expect(find.byIcon(Symbols.keyboard_arrow_down_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
