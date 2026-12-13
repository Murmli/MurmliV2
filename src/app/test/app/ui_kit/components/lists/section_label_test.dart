import 'package:app/app/ui_kit/components/lists/section_label.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

void main() {
  group('SectionLabel', () {
    testWidgets('the text keeps its case and is announced as a heading', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpComponent(tester, const SectionLabel(text: 'Aufräumen'));

      expect(
        tester.getSemantics(find.text('Aufräumen')),
        isSemantics(label: 'Aufräumen', isHeader: true),
      );
      handle.dispose();
    });

    testWidgets('a divider appears only when requested', (tester) async {
      await pumpComponent(tester, const SectionLabel(text: 'Liste'));
      expect(find.byType(Divider), findsNothing);

      await pumpComponent(
        tester,
        const SectionLabel(text: 'Liste', hasDivider: true),
      );
      expect(find.byType(Divider), findsOneWidget);
    });
  });
}
