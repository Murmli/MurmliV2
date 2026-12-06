import 'package:app/app/ui_kit/components/lists/switch_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

void main() {
  group('SwitchEntry', () {
    testWidgets('toggling an entry that is off calls onChanged with true', (
      tester,
    ) async {
      final changes = <bool>[];
      await pumpComponent(
        tester,
        SwitchEntry(
          icon: Icons.bug_report_outlined,
          title: 'Fehlerberichte',
          value: false,
          onChanged: changes.add,
        ),
      );

      await tester.tap(find.byType(SwitchEntry));

      expect(changes, [true]);
    });

    testWidgets('toggling an entry that is on calls onChanged with false', (
      tester,
    ) async {
      final changes = <bool>[];
      await pumpComponent(
        tester,
        SwitchEntry(
          icon: Icons.bug_report_outlined,
          title: 'Fehlerberichte',
          value: true,
          onChanged: changes.add,
        ),
      );

      await tester.tap(find.byType(SwitchEntry));

      expect(changes, [false]);
    });
  });
}
