import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/views/order/shopping_category_order_row.dart';
import 'package:app/app/features/shopping_list/views/order/shopping_category_order_view.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/haptics.dart';
import '../../../../../helpers/reduced_motion.dart';

const _rowStride = 57.0;

class _Reports {
  final orders = <List<MarketCategory>>[];
  var resets = 0;
  var backs = 0;
  var refusals = 0;
}

Widget _view(
  List<MarketCategory> order,
  _Reports reports, {
  bool mayChange = true,
}) => TranslationProvider(
  child: MaterialApp(
    theme: AppTheme.light,
    locale: const Locale('de'),
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    supportedLocales: const [Locale('de')],
    home: ShoppingCategoryOrderView(
      order: order,
      onOrderChanged: reports.orders.add,
      onResetOrder: () => reports.resets++,
      onBack: () => reports.backs++,
      ensureMayChange: () {
        if (!mayChange) {
          reports.refusals++;
        }
        return mayChange;
      },
    ),
  ),
);

Future<_Reports> _pumpOrder(
  WidgetTester tester, {
  List<MarketCategory> order = MarketCategory.values,
  Size size = const Size(400, 4000),
  bool mayChange = true,
}) async {
  disableAnimations(tester);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final reports = _Reports();
  await tester.pumpWidget(_view(order, reports, mayChange: mayChange));
  return reports;
}

List<MarketCategory> _shownOrder(WidgetTester tester) => tester
    .widgetList<ShoppingCategoryOrderRow>(find.byType(ShoppingCategoryOrderRow))
    .map((row) => row.category)
    .toList();

Finder _button(String tooltip) => find.byTooltip(tooltip);

Finder _restoreDefault() => find.text('Standard wiederherstellen');

Finder _iconButton(String tooltip) =>
    find.ancestor(of: _button(tooltip), matching: find.byType(IconButton));

bool _hasFocus(String tooltip) {
  final focused = FocusManager.instance.primaryFocus?.context;
  return focused != null &&
      find
          .descendant(
            of: _iconButton(tooltip),
            matching: find.byElementPredicate((element) => element == focused),
          )
          .evaluate()
          .isNotEmpty;
}

Finder _handle(int index) =>
    find.byIcon(Symbols.drag_indicator_rounded).at(index);

Future<void> _drag(WidgetTester tester, int index, double distance) async {
  final gesture = await tester.startGesture(tester.getCenter(_handle(index)));
  await tester.pump();
  const step = 8.0;
  var moved = 0.0;
  while (moved.abs() < distance.abs()) {
    final delta = distance < 0 ? -step : step;
    await gesture.moveBy(Offset(0, delta));
    await tester.pump();
    moved += delta;
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

Future<void> _performAction(
  WidgetTester tester,
  int rowIndex,
  String label,
) async {
  final node = tester.getSemantics(
    find.byType(ShoppingCategoryOrderRow).at(rowIndex),
  );
  final identifiers = node.getSemanticsData().customSemanticsActionIds ?? [];
  final identifier = identifiers.firstWhere(
    (identifier) => CustomSemanticsAction.getAction(identifier)?.label == label,
  );
  node.owner!.performAction(node.id, SemanticsAction.customAction, identifier);
  await tester.pumpAndSettle();
}

void _expectCompleteOrder(List<MarketCategory> order) {
  expect(order, hasLength(MarketCategory.values.length));
  expect(order.toSet(), MarketCategory.values.toSet());
}

void main() {
  group('ShoppingCategoryOrderView listing', () {
    testWidgets('lists all categories in the given order', (tester) async {
      await _pumpOrder(tester);

      expect(_shownOrder(tester), MarketCategory.values);
    });

    testWidgets('hides restoring the default at the default order and shows '
        'it after a change', (tester) async {
      await _pumpOrder(tester);

      expect(_restoreDefault().hitTestable(), findsNothing);

      await tester.tap(_button('„Gemüse“ nach unten'));
      await tester.pumpAndSettle();

      expect(_restoreDefault().hitTestable(), findsOneWidget);
    });

    testWidgets('disables up on the first and down on the last row', (
      tester,
    ) async {
      await _pumpOrder(tester);

      expect(
        tester.widget<IconButton>(_iconButton('„Gemüse“ nach oben')).onPressed,
        isNull,
      );
      expect(
        tester
            .widget<IconButton>(_iconButton('„Verschiedenes“ nach unten'))
            .onPressed,
        isNull,
      );
    });

    testWidgets('reports the back button', (tester) async {
      final reports = await _pumpOrder(tester);

      await tester.tap(find.byTooltip('Zurück'));

      expect(reports.backs, 1);
    });

    testWidgets('scrolls through all rows while the bar stays at the bottom', (
      tester,
    ) async {
      await _pumpOrder(
        tester,
        order: [
          MarketCategory.values[1],
          MarketCategory.values.first,
          ...MarketCategory.values.skip(2),
        ],
        size: const Size(400, 600),
      );
      final barTop = tester
          .getTopLeft(find.text('Standard wiederherstellen'))
          .dy;

      await tester.drag(find.byType(CustomScrollView), const Offset(0, -2000));
      await tester.pumpAndSettle();

      expect(find.text('Verschiedenes'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Standard wiederherstellen')).dy,
        barTop,
      );
    });

    testWidgets('fits 320 px at large text without overflow', (tester) async {
      await _pumpOrder(tester, size: const Size(320, 4000));
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(find.byIcon(Symbols.keyboard_arrow_down_rounded), findsWidgets);
    });
  });

  group('ShoppingCategoryOrderView changes', () {
    testWidgets('moves a row down and reports the new order', (tester) async {
      final reports = await _pumpOrder(tester);

      await tester.tap(_button('„Gemüse“ nach unten'));
      await tester.pumpAndSettle();

      final expected = [...MarketCategory.values];
      expected.insert(1, expected.removeAt(0));
      expect(reports.orders, [expected]);
      expect(_shownOrder(tester), expected);
    });

    testWidgets('moving up again reports the default order', (tester) async {
      final reports = await _pumpOrder(tester);

      await tester.tap(_button('„Gemüse“ nach unten'));
      await tester.pumpAndSettle();
      await tester.tap(_button('„Gemüse“ nach oben'));
      await tester.pumpAndSettle();

      expect(reports.orders.last, MarketCategory.values);
    });

    testWidgets(
      'a button move plays a selection click and keeps the focus on the same button of the moved row',
      (tester) async {
        final haptics = recordHaptics(tester);
        final reports = await _pumpOrder(tester);

        await tester.tap(_button('„Gemüse“ nach unten'));
        await tester.pumpAndSettle();

        expect(haptics, ['HapticFeedbackType.selectionClick']);
        expect(_hasFocus('„Gemüse“ nach unten'), isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();

        expect(reports.orders.last.indexOf(MarketCategory.vegetables), 2);
      },
    );

    testWidgets('moving into the first place hands the focus to down', (
      tester,
    ) async {
      await _pumpOrder(tester);

      await tester.tap(_button('„Früchte“ nach oben'));
      await tester.pumpAndSettle();

      expect(_hasFocus('„Früchte“ nach unten'), isTrue);
    });

    testWidgets('a long press on the name drags the row', (tester) async {
      final reports = await _pumpOrder(tester);

      final gesture = await tester.startGesture(
        tester.getCenter(find.text('Bäckerei')),
      );
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 100));
      for (var step = 0; step < 20; step++) {
        await gesture.moveBy(const Offset(0, -8));
        await tester.pump();
      }
      await gesture.up();
      await tester.pumpAndSettle();

      expect(reports.orders.single.first, MarketCategory.bakery);
      _expectCompleteOrder(reports.orders.single);
    });

    testWidgets('dropping a row above the first reports at once', (
      tester,
    ) async {
      final reports = await _pumpOrder(tester);

      await _drag(tester, 2, -2 * _rowStride - 20);

      expect(reports.orders, hasLength(1));
      expect(reports.orders.single.first, MarketCategory.bakery);
      _expectCompleteOrder(reports.orders.single);
    });

    testWidgets('the framework action moves up like the button', (
      tester,
    ) async {
      final reports = await _pumpOrder(tester);
      final handle = tester.ensureSemantics();

      await _performAction(tester, 1, 'Nach oben verschieben');

      expect(reports.orders.single.take(2), [
        MarketCategory.fruits,
        MarketCategory.vegetables,
      ]);
      handle.dispose();
    });

    testWidgets('offers each framework action once per row', (tester) async {
      await _pumpOrder(tester);
      final handle = tester.ensureSemantics();

      final identifiers = tester
          .getSemantics(find.byType(ShoppingCategoryOrderRow).at(1))
          .getSemanticsData()
          .customSemanticsActionIds!;
      final labels = [
        for (final identifier in identifiers)
          CustomSemanticsAction.getAction(identifier)!.label,
      ];

      expect(labels, hasLength(labels.toSet().length));
      expect(
        labels,
        containsAll(['Nach oben verschieben', 'Nach unten verschieben']),
      );
      handle.dispose();
    });
  });

  group('ShoppingCategoryOrderView restoring', () {
    testWidgets('cancelling the question reports nothing', (tester) async {
      final reports = await _pumpOrder(tester);
      await tester.tap(_button('„Gemüse“ nach unten'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Standard wiederherstellen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      expect(reports.resets, 0);
      expect(reports.orders, hasLength(1));
      expect(_shownOrder(tester).first, MarketCategory.fruits);
    });

    testWidgets('confirming reports the default and shows it', (tester) async {
      final reports = await _pumpOrder(tester);
      await tester.tap(_button('„Gemüse“ nach unten'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Standard wiederherstellen'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Zurücksetzen'));
      await tester.pumpAndSettle();

      expect(reports.resets, 1);
      expect(reports.orders, hasLength(1));
      expect(_shownOrder(tester), MarketCategory.values);
      expect(_restoreDefault().hitTestable(), findsNothing);
    });
  });

  group('ShoppingCategoryOrderView external order', () {
    testWidgets('keeps the local order when an equal order arrives', (
      tester,
    ) async {
      final reports = await _pumpOrder(tester);
      await tester.tap(_button('„Gemüse“ nach unten'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(_view([...MarketCategory.values], reports));

      expect(_shownOrder(tester).first, MarketCategory.fruits);
    });

    testWidgets('takes a different order from outside', (tester) async {
      final reports = await _pumpOrder(tester);
      await tester.tap(_button('„Gemüse“ nach unten'));
      await tester.pumpAndSettle();

      final reversed = MarketCategory.values.reversed.toList();
      await tester.pumpWidget(_view(reversed, reports));

      expect(_shownOrder(tester), reversed);
    });

    testWidgets('takes the old base order again after a different one', (
      tester,
    ) async {
      final reports = await _pumpOrder(tester);
      await tester.tap(_button('„Gemüse“ nach unten'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        _view(MarketCategory.values.reversed.toList(), reports),
      );
      await tester.pumpWidget(_view([...MarketCategory.values], reports));

      expect(_shownOrder(tester), MarketCategory.values);
    });
  });

  group('ShoppingCategoryOrderView backstop', () {
    testWidgets('fast consecutive changes report complete orders', (
      tester,
    ) async {
      final reports = await _pumpOrder(tester);

      await tester.tap(_button('„Gemüse“ nach unten'));
      await tester.pump();
      await tester.tap(_button('„Gemüse“ nach oben'));
      await tester.pump();
      await tester.tap(_button('„Gemüse“ nach unten'));
      await tester.pump();
      await _drag(tester, 3, -_rowStride - 20);

      expect(reports.orders, hasLength(4));
      reports.orders.forEach(_expectCompleteOrder);
      expect(_shownOrder(tester), reports.orders.last);
    });
  });

  group('ShoppingCategoryOrderView without the right to change', () {
    final changedOrder = MarketCategory.values.reversed.toList();

    final attempts = <String, Future<void> Function(WidgetTester tester)>{
      'dragging a row': (tester) => _drag(tester, 0, 2 * _rowStride),
      'the move button': (tester) =>
          tester.tap(_button('„Verschiedenes“ nach unten')),
      'restoring the default': (tester) => tester.tap(_restoreDefault()),
    };
    for (final MapEntry(key: name, value: attempt) in attempts.entries) {
      testWidgets('$name asks once and leaves the order as it is', (
        tester,
      ) async {
        final reports = await _pumpOrder(
          tester,
          order: changedOrder,
          mayChange: false,
        );
        final haptics = recordHaptics(tester);
        final firstRowTop = tester
            .getTopLeft(find.byType(ShoppingCategoryOrderRow).first)
            .dy;

        await attempt(tester);
        await tester.pumpAndSettle();

        expect(reports.refusals, 1);
        expect(_shownOrder(tester), changedOrder);
        expect(
          tester.getTopLeft(find.byType(ShoppingCategoryOrderRow).first).dy,
          firstRowTop,
        );
        expect(reports.orders, isEmpty);
        expect(reports.resets, 0);
        expect(find.text('Zurücksetzen'), findsNothing);
        expect(haptics, isEmpty);
      });
    }
  });
}
