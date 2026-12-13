import 'package:app/app/features/shopping_list/models/items/measurement_unit.dart';
import 'package:app/app/features/shopping_list/views/editor/shopping_unit_chips.dart';
import 'package:app/app/ui_kit/components/inputs/labeled_text_field.dart';
import 'package:app/app/ui_kit/components/inputs/selectable_chip.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

class _Reports {
  final List<MeasurementUnit?> units = [];
}

Future<_Reports> _pumpChips(
  WidgetTester tester,
  MeasurementUnit? selectedUnit,
) async {
  final reports = _Reports();
  await pumpView(
    tester,
    ShoppingUnitChips(selectedUnit: selectedUnit, onChanged: reports.units.add),
  );
  return reports;
}

SelectableChip _chip(WidgetTester tester, String label) => tester
    .widgetList<SelectableChip>(find.byType(SelectableChip))
    .singleWhere((chip) => chip.label == label);

void main() {
  group('ShoppingUnitChips fixed units', () {
    testWidgets('shows piece, gram, kilogram and more in this order', (
      tester,
    ) async {
      await _pumpChips(tester, null);

      final labels = tester
          .widgetList<SelectableChip>(find.byType(SelectableChip))
          .map((chip) => chip.label);
      expect(labels, ['Stk.', 'g', 'kg', 'Mehr']);
    });

    testWidgets('marks only the chip of the selected unit', (tester) async {
      await _pumpChips(tester, MeasurementUnit.gram);

      expect(_chip(tester, 'g').isSelected, isTrue);
      expect(_chip(tester, 'Stk.').isSelected, isFalse);
      expect(_chip(tester, 'kg').isSelected, isFalse);
    });

    testWidgets('marks no chip without a unit', (tester) async {
      await _pumpChips(tester, null);

      expect(
        tester
            .widgetList<SelectableChip>(find.byType(SelectableChip))
            .any((chip) => chip.isSelected),
        isFalse,
      );
    });

    testWidgets('reports the unit of a tapped unselected chip', (tester) async {
      final reports = await _pumpChips(tester, MeasurementUnit.gram);

      await tester.tap(find.text('kg'));

      expect(reports.units, [MeasurementUnit.kilogram]);
    });

    testWidgets('reports no unit when the selected chip is tapped', (
      tester,
    ) async {
      final reports = await _pumpChips(tester, MeasurementUnit.gram);

      await tester.tap(find.text('g'));

      expect(reports.units, [null]);
    });

    testWidgets('selects no chip for an unknown stored unit', (tester) async {
      await _pumpChips(tester, MeasurementUnit.fromKey('stone'));

      expect(
        tester
            .widgetList<SelectableChip>(find.byType(SelectableChip))
            .any((chip) => chip.isSelected),
        isFalse,
      );
    });

    testWidgets('announces the written-out unit name', (tester) async {
      final handle = tester.ensureSemantics();
      await _pumpChips(tester, null);

      expect(
        tester.getSemantics(find.text('g')),
        isSemantics(label: 'Gramm', isButton: true, hasTapAction: true),
      );
      handle.dispose();
    });
  });

  group('ShoppingUnitChips more menu', () {
    testWidgets('lists the eight other units by name', (tester) async {
      await _pumpChips(tester, null);

      await tester.tap(find.text('Mehr'));
      await tester.pumpAndSettle();

      final names = tester
          .widgetList<MenuItemButton>(find.byType(MenuItemButton))
          .map((button) => (button.child! as Text).data);
      expect(names, [
        'Milliliter',
        'Liter',
        'Esslöffel',
        'Teelöffel',
        'Prise',
        'Scheibe',
        'Dose',
        'Packung',
      ]);
    });

    testWidgets('reports the unit chosen in the menu', (tester) async {
      final reports = await _pumpChips(tester, null);

      await tester.tap(find.text('Mehr'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Milliliter'));
      await tester.pumpAndSettle();

      expect(reports.units, [MeasurementUnit.milliliter]);
      expect(find.byType(MenuItemButton), findsNothing);
    });

    testWidgets('shows a unit from the menu as selected chip before more', (
      tester,
    ) async {
      await _pumpChips(tester, MeasurementUnit.milliliter);

      final labels = tester
          .widgetList<SelectableChip>(find.byType(SelectableChip))
          .map((chip) => chip.label);
      expect(labels, ['Stk.', 'g', 'kg', 'ml', 'Mehr']);
      expect(_chip(tester, 'ml').isSelected, isTrue);
    });

    testWidgets('reports no unit when the extra chip is tapped', (
      tester,
    ) async {
      final reports = await _pumpChips(tester, MeasurementUnit.milliliter);

      await tester.tap(find.text('ml'));

      expect(reports.units, [null]);
    });
  });

  group('ShoppingUnitChips label', () {
    testWidgets('sits at the same inset as the label of a text field', (
      tester,
    ) async {
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await pumpView(
        tester,
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 96,
              child: LabeledTextField(label: 'Menge', controller: controller),
            ),
            Expanded(
              child: ShoppingUnitChips(selectedUnit: null, onChanged: (_) {}),
            ),
          ],
        ),
      );

      double inset(String label, Type owner) =>
          tester.getTopLeft(find.text(label)).dx -
          tester.getTopLeft(find.byType(owner)).dx;
      expect(
        inset('Einheit', ShoppingUnitChips),
        inset('Menge', LabeledTextField),
      );
      expect(inset('Einheit', ShoppingUnitChips), greaterThan(0));
    });
  });

  group('ShoppingUnitChips layout', () {
    testWidgets('fits 320 px without overflow and shows the selected chip', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pumpChips(tester, MeasurementUnit.package);

      expect(tester.takeException(), isNull);
      final selected = tester.getRect(
        find.byWidgetPredicate(
          (widget) => widget is SelectableChip && widget.isSelected,
        ),
      );
      expect(selected.left, greaterThanOrEqualTo(0));
      expect(selected.right, lessThanOrEqualTo(320));
    });

    testWidgets('keeps the menu names readable at 320 px', (tester) async {
      tester.view.physicalSize = const Size(320, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pumpChips(tester, null);

      await tester.tap(find.text('Mehr'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Esslöffel'), findsOneWidget);
    });
  });
}
