import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/recipe_link.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/shopping_list_member.dart';
import 'package:app/app/features/shopping_list/views/items/shopping_item_row.dart';
import 'package:app/app/ui_kit/components/lists/record_markers.dart';
import 'package:app/app/ui_kit/components/people/person_circle.dart';
import 'package:app/app/ui_kit/components/tiles/check_circle.dart';
import 'package:app/app/ui_kit/foundations/app_haptics.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/haptics.dart';
import '../../../../../helpers/pump/pump_view.dart';

ShoppingItem _item({
  String name = 'Milch',
  double? quantity,
  String? unitKey,
  bool checked = false,
  bool aiPending = false,
  RecipeLink? recipeLink,
}) => ShoppingItem(
  id: 'item',
  listId: 'list',
  name: name,
  quantity: quantity,
  unitKey: unitKey,
  category: MarketCategory.dairy,
  checked: checked,
  aiPending: aiPending,
  language: 'de',
  createdAt: DateTime.utc(2026),
  changedAt: DateTime.utc(2026),
  changedBy: null,
  recipeLink: recipeLink,
);

const _recipeLink = RecipeLink(recipeId: 'recipe', recipeName: 'Pfannkuchen');

ShoppingListMember _person([String name = 'Anna']) => ShoppingListMember(
  id: 'member',
  name: name,
  isOwner: false,
  isOwn: false,
  isOwnershipOffered: false,
  colorIndex: 0,
);

class _Calls {
  int toggled = 0;
  int menuOpened = 0;
  int edited = 0;
  int deleted = 0;

  Future<bool> delete() async {
    deleted++;
    return false;
  }
}

Future<_Calls> _pumpRow(
  WidgetTester tester,
  ShoppingItem item, {
  TextDirection textDirection = TextDirection.ltr,
  double textScale = 1,
  ShoppingListMember? lastChangedBy,
  bool isWaitingToSync = false,
}) async {
  final calls = _Calls();
  await pumpView(
    tester,
    Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: ListView(
          children: [
            ShoppingItemRow(
              item: item,
              showDivider: false,
              onToggleChecked: () => calls.toggled++,
              onOpenMenu: () => calls.menuOpened++,
              onEdit: () => calls.edited++,
              onDelete: calls.delete,
              lastChangedBy: lastChangedBy,
              isWaitingToSync: isWaitingToSync,
            ),
          ],
        ),
      ),
    ),
    textDirection: textDirection,
  );
  return calls;
}

void main() {
  setUpAll(() async {
    await AppLocale.en.build();
  });

  tearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));

  group('ShoppingItemRow gestures', () {
    testWidgets('a tap on the check circle only toggles', (tester) async {
      final calls = await _pumpRow(tester, _item());

      await tester.tap(find.byType(CheckCircle));

      expect(
        (calls.toggled, calls.menuOpened, calls.edited, calls.deleted),
        (1, 0, 0, 0),
      );
    });

    testWidgets('a tap on the name only opens the menu', (tester) async {
      final calls = await _pumpRow(tester, _item());

      await tester.tap(find.text('Milch'));

      expect(
        (calls.toggled, calls.menuOpened, calls.edited, calls.deleted),
        (0, 1, 0, 0),
      );
    });

    testWidgets('a long press on the name only edits', (tester) async {
      final calls = await _pumpRow(tester, _item());

      await tester.longPress(find.text('Milch'));

      expect(
        (calls.toggled, calls.menuOpened, calls.edited, calls.deleted),
        (0, 0, 1, 0),
      );
    });

    testWidgets('a long press plays the threshold haptic instead of the '
        'system vibration', (tester) async {
      final haptics = recordHaptics(tester);
      await _pumpRow(tester, _item());

      await tester.longPress(find.text('Milch'));

      expect(haptics, ['HapticFeedbackType.mediumImpact']);
    });

    testWidgets('a long press with haptics switched off edits without any '
        'vibration', (tester) async {
      AppHaptics.enabled = false;
      addTearDown(() => AppHaptics.enabled = true);
      final haptics = recordHaptics(tester);
      final calls = await _pumpRow(tester, _item());

      await tester.longPress(find.text('Milch'));

      expect(calls.edited, 1);
      expect(haptics, isEmpty);
    });

    testWidgets('the check target reaches the top and bottom edge of a row '
        'with a recipe line', (tester) async {
      final calls = await _pumpRow(tester, _item(recipeLink: _recipeLink));
      final rect = tester.getRect(find.byType(ShoppingItemRow));

      await tester.tapAt(Offset(rect.left + 24, rect.top + 2));
      await tester.tapAt(Offset(rect.left + 24, rect.bottom - 2));

      expect((calls.toggled, calls.menuOpened), (2, 0));
    });

    testWidgets('the check target stays at the line start under right to left '
        'text', (tester) async {
      final calls = await _pumpRow(
        tester,
        _item(),
        textDirection: TextDirection.rtl,
      );
      final rect = tester.getRect(find.byType(ShoppingItemRow));

      await tester.tapAt(Offset(rect.right - 24, rect.center.dy));

      expect((calls.toggled, calls.menuOpened), (1, 0));
    });

    for (final textDirection in TextDirection.values) {
      testWidgets('in ${textDirection.name} the tap target of the menu spans '
          'the whole row', (tester) async {
        await _pumpRow(
          tester,
          _item(quantity: 2),
          textDirection: textDirection,
        );

        final row = tester.getRect(find.byType(ShoppingItemRow));
        final target = tester.getRect(
          find.ancestor(of: find.text('Milch'), matching: find.byType(InkWell)),
        );
        expect((target.left, target.right), (row.left, row.right));
      });

      testWidgets('in ${textDirection.name} the keyboard reaches the check '
          'circle before the row and by arrow from the row', (tester) async {
        final calls = await _pumpRow(
          tester,
          _item(),
          textDirection: textDirection,
        );

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect((calls.toggled, calls.menuOpened), (1, 0));

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect((calls.toggled, calls.menuOpened), (1, 1));

        await tester.sendKeyEvent(switch (textDirection) {
          TextDirection.ltr => LogicalKeyboardKey.arrowLeft,
          TextDirection.rtl => LogicalKeyboardKey.arrowRight,
        });
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect((calls.toggled, calls.menuOpened), (2, 1));
      });

      for (final quantity in [2.0, null]) {
        testWidgets(
          'in ${textDirection.name} with the quantity $quantity a tap '
          'right at the line end only toggles',
          (tester) async {
            final calls = await _pumpRow(
              tester,
              _item(quantity: quantity),
              textDirection: textDirection,
            );
            final row = tester.getRect(find.byType(ShoppingItemRow));

            await tester.tapAt(switch (textDirection) {
              TextDirection.ltr => Offset(row.right - 2, row.center.dy),
              TextDirection.rtl => Offset(row.left + 2, row.center.dy),
            });

            expect((calls.toggled, calls.menuOpened), (1, 0));
          },
        );
      }
    }

    testWidgets('a tap on the quantity only toggles', (tester) async {
      final calls = await _pumpRow(
        tester,
        _item(quantity: 1.5, unitKey: 'liter'),
      );

      await tester.tap(find.text('1,5 l'));

      expect(
        (calls.toggled, calls.menuOpened, calls.edited, calls.deleted),
        (1, 0, 0, 0),
      );
    });

    testWidgets('a long press on the quantity only edits', (tester) async {
      final calls = await _pumpRow(
        tester,
        _item(quantity: 1.5, unitKey: 'liter'),
      );

      await tester.longPress(find.text('1,5 l'));

      expect(
        (calls.toggled, calls.menuOpened, calls.edited, calls.deleted),
        (0, 0, 1, 0),
      );
    });

    testWidgets('without a quantity a tap near the line end still toggles', (
      tester,
    ) async {
      final calls = await _pumpRow(tester, _item());
      final rect = tester.getRect(find.byType(ShoppingItemRow));

      await tester.tapAt(Offset(rect.right - 24, rect.center.dy));

      expect((calls.toggled, calls.menuOpened), (1, 0));
    });

    testWidgets('a swipe toward the line end toggles and keeps the row', (
      tester,
    ) async {
      final calls = await _pumpRow(tester, _item());

      await tester.drag(find.text('Milch'), const Offset(400, 0));
      await tester.pumpAndSettle();

      expect((calls.toggled, calls.deleted), (1, 0));
      expect(find.text('Milch'), findsOneWidget);
    });

    testWidgets('a swipe toward the line start deletes', (tester) async {
      final calls = await _pumpRow(tester, _item());

      await tester.drag(find.text('Milch'), const Offset(-400, 0));
      await tester.pumpAndSettle();

      expect(calls.deleted, 1);
    });
  });

  group('ShoppingItemRow semantics', () {
    testWidgets('the check circle is a button that names the action', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final calls = await _pumpRow(tester, _item());

      final node = tester.getSemantics(find.bySemanticsLabel('Milch abhaken'));
      expect(node, isSemantics(isButton: true, hasTapAction: true));
      tester.semantics.tap(find.semantics.byLabel('Milch abhaken'));

      expect(calls.toggled, 1);
      handle.dispose();
    });

    testWidgets('the screen reader reaches the check button before the row', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpRow(tester, _item(quantity: 1.5, unitKey: 'liter'));

      expect(
        tester.semantics.simulatedAccessibilityTraversal().map(
          (node) => node.label,
        ),
        ['Milch abhaken', 'Milch\n1,5 l'],
      );
      handle.dispose();
    });

    testWidgets('the check circle of a checked item offers to reopen it', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pumpRow(tester, _item(checked: true));

      expect(find.bySemanticsLabel('Milch wieder öffnen'), findsOneWidget);
      expect(find.bySemanticsLabel('Milch abhaken'), findsNothing);
      handle.dispose();
    });

    testWidgets('the delete action sits on the labelled node and deletes', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final calls = await _pumpRow(
        tester,
        _item(quantity: 1.5, unitKey: 'liter'),
      );
      const deleteAction = CustomSemanticsAction(label: 'Löschen');
      final menuNode = find.semantics.byLabel(RegExp(r'^Milch\n1,5 l'));

      expect(
        tester.getSemantics(find.text('Milch')),
        isSemantics(isButton: true, label: 'Milch\n1,5 l'),
      );
      expect(
        tester.getSemantics(find.text('1,5 l')),
        isSemantics(label: 'Milch\n1,5 l'),
      );
      tester.semantics.customAction(menuNode, deleteAction);
      expect(calls.deleted, 1);

      await tester.drag(find.text('Milch'), const Offset(-400, 0));
      await tester.pumpAndSettle();
      expect(calls.deleted, 2);
      handle.dispose();
    });
  });

  group('ShoppingItemRow changed by another person', () {
    testWidgets('the circle stands between name and quantity and leaves the '
        'row as high as before', (tester) async {
      final item = _item(quantity: 2, unitKey: 'liter');
      await _pumpRow(tester, item);
      final height = tester.getSize(find.byType(ShoppingItemRow)).height;

      await _pumpRow(tester, item, lastChangedBy: _person());

      final circle = tester.getRect(find.byType(PersonCircle));
      expect(find.text('A'), findsOneWidget);
      expect(
        circle.left,
        greaterThan(tester.getRect(find.text('Milch')).right),
      );
      expect(circle.right, lessThan(tester.getRect(find.text('2 l')).left));
      expect(tester.getSize(find.byType(ShoppingItemRow)).height, height);
    });

    for (final textDirection in TextDirection.values) {
      testWidgets('in ${textDirection.name} a lone circle ends where a '
          'quantity ends', (tester) async {
        double lineEnd(Finder finder) => switch (textDirection) {
          TextDirection.ltr => tester.getRect(finder).right,
          TextDirection.rtl => tester.getRect(finder).left,
        };
        await _pumpRow(
          tester,
          _item(quantity: 3),
          textDirection: textDirection,
        );
        final quantityEnd = lineEnd(find.text('3'));

        await _pumpRow(
          tester,
          _item(),
          textDirection: textDirection,
          lastChangedBy: _person(),
        );

        expect(lineEnd(find.byType(PersonCircle)), quantityEnd);
      });

      for (final textScale in [1.0, 2.0]) {
        testWidgets('in ${textDirection.name} at text scale $textScale the '
            'circle stands right before a short quantity', (tester) async {
          await _pumpRow(
            tester,
            _item(quantity: 3),
            textDirection: textDirection,
            textScale: textScale,
            lastChangedBy: _person(),
          );

          final circle = tester.getRect(find.byType(PersonCircle));
          final quantity = tester.getRect(find.text('3'));
          final gap = switch (textDirection) {
            TextDirection.ltr => quantity.left - circle.right,
            TextDirection.rtl => circle.left - quantity.right,
          };
          expect(gap, AppSpacing.space8);
        });
      }
    }

    for (final (quantity, textScale) in [(2.0, 1.0), (2.0, 2.0), (null, 1.0)]) {
      testWidgets('with the quantity $quantity at text scale $textScale a tap '
          'on the circle only toggles and a long press edits', (tester) async {
        final calls = await _pumpRow(
          tester,
          _item(quantity: quantity),
          lastChangedBy: _person(),
          textScale: textScale,
        );

        await tester.tap(find.byType(PersonCircle));
        expect((calls.toggled, calls.menuOpened, calls.edited), (1, 0, 0));

        await tester.longPress(find.byType(PersonCircle));
        expect((calls.toggled, calls.menuOpened, calls.edited), (1, 0, 1));
      });
    }

    testWidgets('a lone circle below the name belongs to the row and adds only '
        'its own height', (tester) async {
      await _pumpRow(tester, _item(), textScale: 2);
      final nameHeight = tester.getSize(find.text('Milch')).height;

      final calls = await _pumpRow(
        tester,
        _item(),
        lastChangedBy: _person(),
        textScale: 2,
      );
      await tester.tap(find.byType(PersonCircle));

      expect((calls.toggled, calls.menuOpened), (0, 1));
      expect(
        tester.getSize(find.byType(ShoppingItemRow)).height,
        nameHeight +
            tester.getSize(find.byType(PersonCircle)).height +
            2 * AppSpacing.space8,
      );
    });

    testWidgets('without a quantity a tap near the line end still toggles', (
      tester,
    ) async {
      final calls = await _pumpRow(tester, _item(), lastChangedBy: _person());
      final rect = tester.getRect(find.byType(ShoppingItemRow));

      await tester.tapAt(Offset(rect.right - 24, rect.center.dy));

      expect((calls.toggled, calls.menuOpened), (1, 0));
    });

    for (final (quantity, textScale, label) in [
      (2.0, 1.0, 'Milch\n2 l\nZuletzt geändert von Anna'),
      (2.0, 2.0, 'Milch\n2 l\nZuletzt geändert von Anna'),
      (null, 1.0, 'Milch\nZuletzt geändert von Anna'),
      (null, 2.0, 'Milch\nZuletzt geändert von Anna'),
    ]) {
      testWidgets('with the quantity $quantity at text scale $textScale the '
          'screen reader hears the person instead of the letter', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        await _pumpRow(
          tester,
          _item(quantity: quantity, unitKey: quantity == null ? null : 'liter'),
          lastChangedBy: _person(),
          textScale: textScale,
        );

        expect(
          tester.getSemantics(find.text('Milch')),
          isSemantics(isButton: true, label: label),
        );
        handle.dispose();
      });
    }

    for (final textDirection in TextDirection.values) {
      for (final textScale in [1.0, 1.4, 1.5, 2.0, 3.1]) {
        for (final (description, quantity, checked) in [
          ('a long quantity', 999999.999, false),
          ('no quantity', null, false),
          ('a checked item', 2.0, true),
        ]) {
          testWidgets('$description fits a width of 320 at text scale '
              '$textScale in ${textDirection.name}', (tester) async {
            tester.view
              ..physicalSize = const Size(320, 700)
              ..devicePixelRatio = 1;
            addTearDown(tester.view.reset);

            await _pumpRow(
              tester,
              _item(
                name: 'Haferflocken kernig aus ökologischem Anbau',
                quantity: quantity,
                unitKey: 'gram',
                checked: checked,
              ),
              lastChangedBy: _person('Annemarie ' * 4),
              textDirection: textDirection,
              textScale: textScale,
            );

            expect(tester.takeException(), isNull);
            final content = const EdgeInsets.symmetric(
              horizontal: AppSpacing.space16,
            ).deflateRect(tester.getRect(find.byType(ShoppingItemRow)));
            final circle = tester.getRect(find.byType(PersonCircle));
            final name = tester.getRect(find.textContaining('Haferflocken'));
            expect(content.expandToInclude(circle), content);
            expect(content.expandToInclude(name), content);
            expect(name.overlaps(circle), isFalse);
            expect(name.width, greaterThan(60));
          });
        }
      }
    }
  });

  group('ShoppingItemRow markers', () {
    void useNarrowScreen(WidgetTester tester) {
      tester.view
        ..physicalSize = const Size(320, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
    }

    double rowHeight(WidgetTester tester) =>
        tester.getSize(find.byType(ShoppingItemRow)).height;

    for (final textScale in [1.0, 1.4]) {
      testWidgets('leave the row as high as before at text scale $textScale, '
          'also with a name that just fills its line', (tester) async {
        useNarrowScreen(tester);
        Future<double> heightOf(
          String name, {
          bool isWaitingToSync = false,
          bool aiPending = false,
        }) async {
          await _pumpRow(
            tester,
            _item(name: name, aiPending: aiPending),
            isWaitingToSync: isWaitingToSync,
            textScale: textScale,
          );
          return rowHeight(tester);
        }

        final oneLineHeight = await heightOf('a');
        var name = 'a';
        while (await heightOf('${name}a') == oneLineHeight) {
          name += 'a';
        }

        expect(name.length, greaterThan(5));
        for (final (isWaitingToSync, aiPending) in [
          (true, false),
          (false, true),
          (true, true),
        ]) {
          expect(
            await heightOf(
              name,
              isWaitingToSync: isWaitingToSync,
              aiPending: aiPending,
            ),
            oneLineHeight,
          );
        }
      });
    }

    for (final textDirection in TextDirection.values) {
      testWidgets('in ${textDirection.name} they stand between circle and '
          'quantity, the device before the AI', (tester) async {
        await _pumpRow(
          tester,
          _item(quantity: 3, aiPending: true),
          textDirection: textDirection,
          lastChangedBy: _person(),
          isWaitingToSync: true,
        );

        final centers = [
          for (final finder in [
            find.text('Milch'),
            find.byType(PersonCircle),
            find.byIcon(RecordMarker.onlyOnDevice.symbol),
            find.byIcon(RecordMarker.awaitingAi.symbol),
            find.text('3'),
          ])
            tester.getCenter(finder).dx,
        ];
        expect(centers, switch (textDirection) {
          TextDirection.ltr => [...centers]..sort(),
          TextDirection.rtl => [
            ...centers,
          ]..sort((first, second) => second.compareTo(first)),
        });
      });

      for (final textScale in [1.0, 1.4, 1.5, 2.0, 3.1]) {
        testWidgets('fit a width of 320 with circle, quantity and a long name '
            'at text scale $textScale in ${textDirection.name}', (
          tester,
        ) async {
          useNarrowScreen(tester);

          await _pumpRow(
            tester,
            _item(
              name: 'Haferflocken kernig aus ökologischem Anbau',
              quantity: 500,
              unitKey: 'gram',
              aiPending: true,
            ),
            lastChangedBy: _person(),
            isWaitingToSync: true,
            textDirection: textDirection,
            textScale: textScale,
          );

          expect(tester.takeException(), isNull);
          final content = const EdgeInsets.symmetric(
            horizontal: AppSpacing.space16,
          ).deflateRect(tester.getRect(find.byType(ShoppingItemRow)));
          final name = tester.getRect(find.textContaining('Haferflocken'));
          for (final part in [
            find.byType(PersonCircle),
            find.byType(RecordMarkers),
            find.text('500 g'),
          ]) {
            final rect = tester.getRect(part);
            expect(content.expandToInclude(rect), content);
            expect(name.overlaps(rect), isFalse);
          }
        });
      }
    }

    for (final (textScale, quantity, toggled, menuOpened) in [
      (1.0, null, 1, 0),
      (2.0, 2.0, 1, 0),
      (2.0, null, 0, 1),
    ]) {
      testWidgets('a tap on them at text scale $textScale with the quantity '
          '$quantity acts like one on a circle there', (tester) async {
        final calls = await _pumpRow(
          tester,
          _item(quantity: quantity, aiPending: true),
          textScale: textScale,
        );

        await tester.tap(find.byType(RecordMarkers));

        expect((calls.toggled, calls.menuOpened), (toggled, menuOpened));
      });
    }

    for (final (locale, checkLabel, label) in [
      (
        AppLocale.de,
        'Milch abhaken',
        'Milch\n2 l\nZuletzt geändert von Anna\nNur auf diesem Gerät\n'
            'Noch nicht von der KI bearbeitet',
      ),
      (
        AppLocale.en,
        'Check off Milch',
        'Milch\n2 l\nLast changed by Anna\nOnly on this device\n'
            'Not yet processed by the AI',
      ),
    ]) {
      testWidgets('the screen reader hears their meaning last in '
          '${locale.languageCode}', (tester) async {
        LocaleSettings.setLocaleSync(locale);
        final handle = tester.ensureSemantics();
        await _pumpRow(
          tester,
          _item(quantity: 2, unitKey: 'liter', aiPending: true),
          lastChangedBy: _person(),
          isWaitingToSync: true,
        );

        expect(
          tester.semantics.simulatedAccessibilityTraversal().map(
            (node) => node.label,
          ),
          [checkLabel, label],
        );
        handle.dispose();
      });
    }

    testWidgets('the screen reader hears a single marker without quantity and '
        'person', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpRow(tester, _item(aiPending: true));

      expect(
        tester.getSemantics(find.text('Milch')),
        isSemantics(label: 'Milch\nNoch nicht von der KI bearbeitet'),
      );
      handle.dispose();
    });
  });

  group('ShoppingItemRow large text', () {
    final item = _item(quantity: 2, unitKey: 'liter');

    testWidgets('at twice the text size the quantity stands below the name '
        'and a tap on it only toggles', (tester) async {
      final calls = await _pumpRow(tester, item, textScale: 2);

      final name = tester.getRect(find.text('Milch'));
      final quantity = tester.getRect(find.text('2 l'));
      expect(quantity.top, greaterThanOrEqualTo(name.bottom));
      expect(quantity.left, name.left);

      await tester.tap(find.text('2 l'));

      expect((calls.toggled, calls.menuOpened), (1, 0));
    });

    testWidgets('at the normal text size the quantity stands beside the name', (
      tester,
    ) async {
      await _pumpRow(tester, item);

      final name = tester.getRect(find.text('Milch'));
      final quantity = tester.getRect(find.text('2 l'));
      expect(quantity.left, greaterThan(name.right));
      expect(quantity.center.dy, closeTo(name.center.dy, 1));
    });
  });

  group('ShoppingItemRow content', () {
    testWidgets('an open item with a recipe link shows the recipe name', (
      tester,
    ) async {
      await _pumpRow(tester, _item(recipeLink: _recipeLink));

      expect(find.text('Pfannkuchen'), findsOneWidget);
    });

    testWidgets('a checked item hides the recipe name', (tester) async {
      await _pumpRow(tester, _item(checked: true, recipeLink: _recipeLink));

      expect(find.text('Pfannkuchen'), findsNothing);
    });

    testWidgets('an open item without a recipe link shows no recipe line', (
      tester,
    ) async {
      await _pumpRow(tester, _item());

      expect(find.text('Pfannkuchen'), findsNothing);
    });

    testWidgets('a checked item strikes its name through', (tester) async {
      await _pumpRow(tester, _item(checked: true));

      final style = tester.widget<Text>(find.text('Milch')).style;
      expect(style?.decoration, TextDecoration.lineThrough);
    });

    testWidgets('an item without quantity and unit shows no quantity text', (
      tester,
    ) async {
      await _pumpRow(tester, _item());

      expect(find.byType(Text), findsOneWidget);
    });

    testWidgets('a long name wraps to at most two lines, grows the row and '
        'keeps check circle and quantity centered at the line ends', (
      tester,
    ) async {
      await _pumpRow(
        tester,
        _item(
          name: 'Haferflocken kernig aus ökologischem Anbau ' * 12,
          quantity: 2,
        ),
      );

      final nameFinder = find.textContaining('Haferflocken');
      final rect = tester.getRect(find.byType(ShoppingItemRow));
      final nameHeight = tester.getSize(nameFinder).height;
      final lineHeight = tester.getSize(find.text('2')).height;
      expect(nameHeight, greaterThan(lineHeight * 1.5));
      expect(nameHeight, lessThan(lineHeight * 2.5));
      expect(rect.height, greaterThan(kMinInteractiveDimension));
      expect(
        tester.getCenter(find.byType(CheckCircle)).dy,
        closeTo(rect.center.dy, 0.5),
      );
      expect(tester.getCenter(find.text('2')).dy, closeTo(rect.center.dy, 0.5));
      expect(
        tester.getRect(find.text('2')).right,
        closeTo(rect.right - AppSpacing.space16, 0.5),
      );
      expect(tester.takeException(), isNull);
    });
  });
}
