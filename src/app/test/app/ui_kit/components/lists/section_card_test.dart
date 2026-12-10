import 'package:app/app/ui_kit/components/lists/section_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

void main() {
  group('SectionCard', () {
    testWidgets('the title is announced as a header', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        const SectionCard(title: 'Darstellung', children: [Text('Inhalt')]),
      );

      expect(
        tester.getSemantics(find.text('Darstellung')),
        isSemantics(label: 'Darstellung', isHeader: true),
      );
      handle.dispose();
    });
  });
}
