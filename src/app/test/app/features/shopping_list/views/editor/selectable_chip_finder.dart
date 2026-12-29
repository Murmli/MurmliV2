import 'package:app/app/ui_kit/components/inputs/selectable_chip.dart';
import 'package:flutter_test/flutter_test.dart';

SelectableChip selectableChipOf(WidgetTester tester, String label) => tester
    .widgetList<SelectableChip>(find.byType(SelectableChip))
    .singleWhere((chip) => chip.label == label);
