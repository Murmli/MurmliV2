import 'dart:math' as math;

import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_edit.dart';
import 'package:app/app/features/shopping_list/views/editor/shopping_item_editor_view.dart';
import 'package:app/app/ui_kit/components/inputs/labeled_text_field.dart';
import 'package:app/app/ui_kit/components/inputs/scrolling_chip_row.dart';
import 'package:app/app/ui_kit/components/inputs/select_field.dart';
import 'package:app/app/ui_kit/components/inputs/selectable_chip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';
import '../../../../../helpers/reduced_motion.dart';

const _invalidQuantityText =
    'Menge ungültig. Erlaubt ist eine Zahl über 0 bis 999.999,999 mit höchstens drei Nachkommastellen.';
const _zeroQuantityText = 'Die Menge muss größer als 0 sein.';

ShoppingItem _item({
  String name = 'Milch',
  double? quantity,
  String? unitKey,
  MarketCategory category = MarketCategory.dairy,
}) => ShoppingItem(
  id: 'item',
  listId: 'list',
  name: name,
  quantity: quantity,
  unitKey: unitKey,
  category: category,
  checked: false,
  language: 'de',
  createdAt: DateTime.utc(2026),
  changedAt: DateTime.utc(2026),
  changedBy: null,
  recipeLink: null,
);

class _Calls {
  final saved = <ShoppingItemEdit>[];
  var deleteCount = 0;
}

ShoppingItemEditorView _editor(_Calls calls, ShoppingItem item) =>
    ShoppingItemEditorView(
      item: item,
      categoryOrder: MarketCategory.values,
      onSave: calls.saved.add,
      onDelete: () => calls.deleteCount++,
    );

Future<_Calls> _pump(
  WidgetTester tester,
  ShoppingItem item, {
  Size size = const Size(800, 1000),
}) async {
  disableAnimations(tester);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = _Calls();
  await pumpView(tester, _editor(calls, item));
  return calls;
}

Finder get _nameField => find.byType(TextField).at(0);

Finder get _quantityField => find.byType(TextField).at(1);

Finder get _saveButton => find.widgetWithText(FilledButton, 'Speichern');

Finder get _decreaseButton => find.byTooltip('Menge verringern');

Finder get _increaseButton => find.byTooltip('Menge erhöhen');

bool _isStepEnabled(WidgetTester tester, Finder button) =>
    tester
        .widget<IconButton>(
          find.ancestor(of: button, matching: find.byType(IconButton)),
        )
        .onPressed !=
    null;

bool _isSaveEnabled(WidgetTester tester) =>
    tester.widget<FilledButton>(_saveButton).onPressed != null;

String _textOf(WidgetTester tester, Finder field) =>
    tester.widget<TextField>(field).controller!.text;

SelectableChip _chip(WidgetTester tester, String label) => tester
    .widgetList<SelectableChip>(find.byType(SelectableChip))
    .singleWhere((chip) => chip.label == label);

Future<void> _tapChip(WidgetTester tester, String label) async {
  await tester.tap(find.widgetWithText(SelectableChip, label));
  await tester.pump();
}

Future<void> _chooseCategory(WidgetTester tester, String name) async {
  await tester.tap(find.byType(SelectField));
  await tester.pumpAndSettle();
  await tester.tap(find.text(name));
  await tester.pumpAndSettle();
}

void main() {
  group('ShoppingItemEditorView prefill', () {
    testWidgets('shows name, quantity in the app language, unit and category', (
      tester,
    ) async {
      await _pump(tester, _item(quantity: 1.5, unitKey: 'liter'));

      expect(_textOf(tester, _nameField), 'Milch');
      expect(_textOf(tester, _quantityField), '1,5');
      expect(_chip(tester, 'l').isSelected, isTrue);
      expect(find.text('Milchprodukte'), findsOneWidget);
    });

    testWidgets('leaves quantity empty and every chip off without both', (
      tester,
    ) async {
      await _pump(tester, _item());

      expect(_textOf(tester, _quantityField), isEmpty);
      expect(
        tester
            .widgetList<SelectableChip>(find.byType(SelectableChip))
            .any((chip) => chip.isSelected),
        isFalse,
      );
    });

    testWidgets('selects no chip for a stored unit this version lacks', (
      tester,
    ) async {
      await _pump(tester, _item(quantity: 3, unitKey: 'bunch'));

      expect(
        tester
            .widgetList<SelectableChip>(find.byType(SelectableChip))
            .any((chip) => chip.isSelected),
        isFalse,
      );
    });
  });

  group('ShoppingItemEditorView save rules', () {
    testWidgets('blocks saving an empty name', (tester) async {
      await _pump(tester, _item());

      await tester.enterText(_nameField, '');
      await tester.pump();

      expect(_isSaveEnabled(tester), isFalse);
    });

    testWidgets('blocks saving a name of only spaces', (tester) async {
      await _pump(tester, _item());

      await tester.enterText(_nameField, '   ');
      await tester.pump();

      expect(_isSaveEnabled(tester), isFalse);
    });

    for (final quantity in ['1000000', '1,2345']) {
      testWidgets(
        'explains and blocks the hopeless quantity "$quantity" at once',
        (tester) async {
          final handle = tester.ensureSemantics();
          await _pump(tester, _item());

          await tester.enterText(_quantityField, quantity);
          await tester.pump();

          expect(find.text(_invalidQuantityText), findsOneWidget);
          expect(
            find.semantics
                .byLabel(_invalidQuantityText)
                .evaluate()
                .where(
                  (node) => isSemantics(isLiveRegion: true).matches(node, {}),
                )
                .length,
            1,
          );
          expect(
            tester
                .widgetList<LabeledTextField>(find.byType(LabeledTextField))
                .where((field) => field.hasError)
                .map((field) => field.label),
            ['Menge'],
          );
          expect(_isSaveEnabled(tester), isFalse);
          handle.dispose();
        },
      );
    }

    for (final prefix in ['0', '0,', '0,0']) {
      testWidgets('waits with the error while "$prefix" can still grow', (
        tester,
      ) async {
        await _pump(tester, _item());

        await tester.enterText(_quantityField, prefix);
        await tester.pump();

        expect(find.text(_invalidQuantityText), findsNothing);
        expect(_isSaveEnabled(tester), isFalse);
      });
    }

    testWidgets('enables saving once the prefix grows into a valid quantity', (
      tester,
    ) async {
      await _pump(tester, _item());
      await tester.enterText(_quantityField, '0');
      await tester.pump();

      await tester.enterText(_quantityField, '0,5');
      await tester.pump();

      expect(_isSaveEnabled(tester), isTrue);
      expect(find.text(_invalidQuantityText), findsNothing);
    });

    testWidgets('explains a prefix as soon as the quantity field is left', (
      tester,
    ) async {
      await _pump(tester, _item());
      await tester.enterText(_quantityField, '0');
      await tester.pump();

      await tester.enterText(_nameField, 'Brot');
      await tester.pump();

      expect(find.text(_zeroQuantityText), findsOneWidget);
      expect(find.text(_invalidQuantityText), findsNothing);
      expect(_isSaveEnabled(tester), isFalse);
    });

    testWidgets('explains a complete zero with its own message at once', (
      tester,
    ) async {
      await _pump(tester, _item());

      await tester.enterText(_quantityField, '0,000');
      await tester.pump();

      expect(find.text(_zeroQuantityText), findsOneWidget);
      expect(find.text(_invalidQuantityText), findsNothing);
    });

    testWidgets('hides the error of a prefix again when it regains focus', (
      tester,
    ) async {
      await _pump(tester, _item());
      await tester.enterText(_quantityField, '0');
      await tester.enterText(_nameField, 'Brot');
      await tester.pump();

      await tester.showKeyboard(_quantityField);
      await tester.pump();

      expect(find.text(_zeroQuantityText), findsNothing);
    });

    testWidgets('hides the error again after the quantity is fixed', (
      tester,
    ) async {
      await _pump(tester, _item());
      await tester.enterText(_quantityField, '1,2345');
      await tester.pump();

      await tester.enterText(_quantityField, '2');
      await tester.pump();

      expect(find.text(_invalidQuantityText), findsNothing);
      expect(_isSaveEnabled(tester), isTrue);
    });

    testWidgets('blocks saving an unchanged item', (tester) async {
      await _pump(tester, _item(quantity: 1.5, unitKey: 'liter'));

      expect(_isSaveEnabled(tester), isFalse);
    });

    testWidgets('blocks saving a quantity written differently but equal', (
      tester,
    ) async {
      await _pump(tester, _item(quantity: 1.5, unitKey: 'liter'));

      await tester.enterText(_quantityField, '1.50');
      await tester.pump();

      expect(_isSaveEnabled(tester), isFalse);
    });

    testWidgets('blocks saving a name that differs only in spaces', (
      tester,
    ) async {
      await _pump(tester, _item());

      await tester.enterText(_nameField, ' Milch  ');
      await tester.pump();

      expect(_isSaveEnabled(tester), isFalse);
    });

    testWidgets('enables saving after a change of name, quantity, unit or '
        'category and blocks it again once each is reverted', (tester) async {
      await _pump(tester, _item(quantity: 1.5, unitKey: 'gram'));
      final changes =
          <(String, Future<void> Function(), Future<void> Function())>[
            (
              'name',
              () => tester.enterText(_nameField, 'Hafermilch'),
              () => tester.enterText(_nameField, 'Milch'),
            ),
            (
              'quantity',
              () => tester.enterText(_quantityField, '2'),
              () => tester.enterText(_quantityField, '1,5'),
            ),
            ('unit', () => _tapChip(tester, 'kg'), () => _tapChip(tester, 'g')),
            (
              'category',
              () => _chooseCategory(tester, 'Früchte'),
              () => _chooseCategory(tester, 'Milchprodukte'),
            ),
          ];

      for (final (field, change, revert) in changes) {
        await change();
        await tester.pump();
        expect(_isSaveEnabled(tester), isTrue, reason: 'changed $field');

        await revert();
        await tester.pump();
        expect(_isSaveEnabled(tester), isFalse, reason: 'reverted $field');
      }
    });

    testWidgets('shows "optional" in the empty quantity field', (tester) async {
      await _pump(tester, _item());

      expect(find.text('optional'), findsOneWidget);
    });

    testWidgets('saves a unit without quantity', (tester) async {
      final calls = await _pump(tester, _item());

      await _tapChip(tester, 'g');
      await tester.tap(_saveButton);

      expect(calls.saved.single.quantity, isNull);
      expect(calls.saved.single.unitKey, 'gram');
    });
  });

  group('ShoppingItemEditorView result', () {
    testWidgets('reports trimmed name, quantity, unit and category once', (
      tester,
    ) async {
      final calls = await _pump(tester, _item(quantity: 1.5, unitKey: 'liter'));

      await tester.enterText(_nameField, '  Hafermilch  ');
      await tester.enterText(_quantityField, '2,25');
      await tester.pump();
      await tester.tap(_saveButton);
      await tester.tap(_saveButton);
      await tester.pump();

      expect(calls.saved, [
        const ShoppingItemEdit(
          name: 'Hafermilch',
          quantity: 2.25,
          unitKey: 'liter',
          category: MarketCategory.dairy,
        ),
      ]);
      expect(_isSaveEnabled(tester), isFalse);
    });

    testWidgets('hands an unknown stored unit back unchanged', (tester) async {
      final calls = await _pump(tester, _item(quantity: 3, unitKey: 'bunch'));

      await tester.enterText(_nameField, 'Petersilie');
      await tester.pump();
      await tester.tap(_saveButton);

      expect(calls.saved.single.unitKey, 'bunch');
      expect(calls.saved.single.quantity, 3);
    });

    testWidgets('shows a unit picked from the menu before more', (
      tester,
    ) async {
      final calls = await _pump(tester, _item());

      await tester.tap(find.widgetWithText(SelectableChip, 'Mehr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Milliliter'));
      await tester.pumpAndSettle();
      await tester.tap(_saveButton);

      expect(calls.saved.single.unitKey, 'milliliter');
    });

    testWidgets('keeps name and quantity through unit and category changes', (
      tester,
    ) async {
      final calls = await _pump(tester, _item(quantity: 1.5, unitKey: 'liter'));

      await _tapChip(tester, 'kg');
      await _tapChip(tester, 'kg');
      await _tapChip(tester, 'g');
      await _chooseCategory(tester, 'Früchte');

      expect(_textOf(tester, _nameField), 'Milch');
      expect(_textOf(tester, _quantityField), '1,5');
      expect(find.text('Früchte'), findsOneWidget);
      await tester.tap(_saveButton);

      expect(calls.saved, [
        const ShoppingItemEdit(
          name: 'Milch',
          quantity: 1.5,
          unitKey: 'gram',
          category: MarketCategory.fruits,
        ),
      ]);
    });

    testWidgets('clears the unit when the selected chip is tapped again', (
      tester,
    ) async {
      final calls = await _pump(tester, _item(unitKey: 'gram'));

      await _tapChip(tester, 'g');
      await tester.tap(_saveButton);

      expect(calls.saved.single.unitKey, isNull);
    });
  });

  group('ShoppingItemEditorView category choice', () {
    testWidgets('closes only the choice and keeps the editor open', (
      tester,
    ) async {
      final calls = await _pump(tester, _item());

      await tester.tap(find.byType(SelectField));
      await tester.pumpAndSettle();
      expect(find.text('Kategorie wählen'), findsOneWidget);
      await tester.tap(find.text('Gemüse'));
      await tester.pumpAndSettle();

      expect(find.text('Kategorie wählen'), findsNothing);
      expect(find.text('Artikel bearbeiten'), findsOneWidget);
      expect(calls.saved, isEmpty);
    });

    testWidgets('keeps the editor when the choice is dismissed', (
      tester,
    ) async {
      await _pump(tester, _item());

      await tester.tap(find.byType(SelectField));
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.text('Milchprodukte'), findsOneWidget);
    });

    testWidgets('writes nothing when the editor is gone before the choice', (
      tester,
    ) async {
      disableAnimations(tester);
      tester.view
        ..physicalSize = const Size(800, 1000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final isEditorShown = ValueNotifier(true);
      addTearDown(isEditorShown.dispose);
      final calls = _Calls();
      await pumpView(
        tester,
        ValueListenableBuilder(
          valueListenable: isEditorShown,
          builder: (context, isShown, _) =>
              isShown ? _editor(calls, _item()) : const SizedBox(),
        ),
      );
      await tester.tap(find.byType(SelectField));
      await tester.pumpAndSettle();

      isEditorShown.value = false;
      await tester.pump();
      await tester.tap(find.text('Gemüse'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(calls.saved, isEmpty);
    });
  });

  group('ShoppingItemEditorView input limits', () {
    testWidgets('cuts a name at 256 UTF-16 units', (tester) async {
      await _pump(tester, _item());

      await tester.enterText(_nameField, 'a' * 300);

      expect(_textOf(tester, _nameField).length, 256);
    });

    testWidgets('never splits a surrogate pair at the limit', (tester) async {
      await _pump(tester, _item());

      await tester.enterText(_nameField, '${'a' * 255}😀');

      expect(_textOf(tester, _nameField), 'a' * 255);
    });

    testWidgets('accepts only digits, point and comma in the quantity', (
      tester,
    ) async {
      await _pump(tester, _item());

      await tester.enterText(_quantityField, '1a,5e-');

      expect(_textOf(tester, _quantityField), '1,5');
    });
  });

  group('ShoppingItemEditorView layout', () {
    testWidgets('keeps the actions above an open keyboard', (tester) async {
      await _pump(tester, _item(), size: const Size(800, 600));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      addTearDown(tester.view.resetViewInsets);
      await tester.pump();

      expect(tester.getRect(_saveButton).bottom, lessThanOrEqualTo(300));
      expect(tester.takeException(), isNull);
    });

    testWidgets('lines up every unit chip in one row beside the quantity', (
      tester,
    ) async {
      await _pump(tester, _item(), size: const Size(320, 800));

      final quantityFieldCenter = tester.getCenter(_quantityField).dy;
      final chipCenters = tester
          .widgetList<SelectableChip>(find.byType(SelectableChip))
          .map((chip) => tester.getCenter(find.byWidget(chip)).dy)
          .toSet();
      expect(chipCenters, {quantityFieldCenter});
      final chipStarts = tester
          .widgetList<SelectableChip>(find.byType(SelectableChip))
          .map((chip) => tester.getTopLeft(find.byWidget(chip)).dx)
          .toList();
      expect(chipStarts.last, chipStarts.reduce(math.max));
      expect(
        tester.getTopRight(find.widgetWithText(SelectableChip, 'Mehr')).dx,
        greaterThan(tester.getTopRight(find.byType(ScrollingChipRow)).dx),
      );
    });

    testWidgets('scrolls a selected unit at the end of the row into view', (
      tester,
    ) async {
      await _pump(
        tester,
        _item(quantity: 250, unitKey: 'milliliter'),
        size: const Size(320, 800),
      );
      await tester.pump();

      final row = tester.getRect(find.byType(ScrollingChipRow));
      final chip = tester.getRect(find.widgetWithText(SelectableChip, 'ml'));
      expect(chip.left, greaterThanOrEqualTo(row.left));
      expect(chip.right, lessThanOrEqualTo(row.right));
    });

    testWidgets('fits 320 px with a long name, a menu unit and an error', (
      tester,
    ) async {
      await _pump(
        tester,
        _item(
          name: 'Haferflocken kernig aus ökologischem Anbau, glutenfrei',
          unitKey: 'milliliter',
          category: MarketCategory.grainsAndPasta,
        ),
        size: const Size(320, 800),
      );

      await tester.enterText(_quantityField, '1000000');
      await tester.pump();

      expect(tester.takeException(), isNull);
    });
  });
  group('ShoppingItemEditorView delete', () {
    testWidgets('reports deleting the item without saving it', (tester) async {
      final calls = await _pump(tester, _item());

      await tester.tap(find.widgetWithText(TextButton, 'Artikel löschen'));

      expect(calls.deleteCount, 1);
      expect(calls.saved, isEmpty);
    });
  });

  group('ShoppingItemEditorView quantity stepper', () {
    for (final unitKey in [null, 'piece', 'package']) {
      testWidgets('shows minus and plus for the unit $unitKey', (tester) async {
        await _pump(tester, _item(unitKey: unitKey));

        expect(_decreaseButton, findsOneWidget);
        expect(_increaseButton, findsOneWidget);
      });
    }

    testWidgets('hides minus and plus for a measured unit', (tester) async {
      await _pump(tester, _item(quantity: 500, unitKey: 'gram'));

      expect(_decreaseButton, findsNothing);
      expect(_increaseButton, findsNothing);
    });

    testWidgets('shows minus and plus once a counted unit is chosen', (
      tester,
    ) async {
      await _pump(tester, _item(quantity: 500, unitKey: 'gram'));

      await _tapChip(tester, 'g');

      expect(_increaseButton, findsOneWidget);
    });

    testWidgets('plus on an empty quantity sets one and enables saving', (
      tester,
    ) async {
      final calls = await _pump(tester, _item());

      await tester.tap(_increaseButton);
      await tester.pump();
      await tester.tap(_saveButton);

      expect(_textOf(tester, _quantityField), '1');
      expect(calls.saved.single.quantity, 1);
    });

    testWidgets('minus is off for an empty quantity and at one', (
      tester,
    ) async {
      await _pump(tester, _item());

      expect(_isStepEnabled(tester, _decreaseButton), isFalse);

      await tester.tap(_increaseButton);
      await tester.pump();

      expect(_isStepEnabled(tester, _decreaseButton), isFalse);
      expect(_textOf(tester, _quantityField), '1');
    });

    testWidgets('steps a typed quantity by one in the app language', (
      tester,
    ) async {
      await _pump(tester, _item(quantity: 2, unitKey: 'piece'));

      await tester.enterText(_quantityField, '2,5');
      await tester.pump();
      await tester.tap(_increaseButton);
      await tester.pump();
      expect(_textOf(tester, _quantityField), '3,5');

      await tester.tap(_decreaseButton);
      await tester.tap(_decreaseButton);
      await tester.pump();
      expect(_textOf(tester, _quantityField), '1,5');
    });

    testWidgets('stepping back to the stored quantity disables saving', (
      tester,
    ) async {
      await _pump(tester, _item(quantity: 2, unitKey: 'piece'));

      await tester.tap(_increaseButton);
      await tester.pump();
      expect(_isSaveEnabled(tester), isTrue);

      await tester.tap(_decreaseButton);
      await tester.pump();
      expect(_isSaveEnabled(tester), isFalse);
    });

    testWidgets('both buttons are off for an invalid quantity', (tester) async {
      await _pump(tester, _item(quantity: 2, unitKey: 'piece'));

      await tester.enterText(_quantityField, '1,2345');
      await tester.pump();

      expect(_isStepEnabled(tester, _decreaseButton), isFalse);
      expect(_isStepEnabled(tester, _increaseButton), isFalse);
    });
  });
}
