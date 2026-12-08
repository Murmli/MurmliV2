import 'package:app/app/ui_kit/components/lists/section_label.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

void main() {
  group('SectionLabel', () {
    testWidgets('the text is shown in capitals', (tester) async {
      await pumpComponent(tester, const SectionLabel(text: 'Aufräumen'));

      expect(find.text('AUFRÄUMEN'), findsOneWidget);
      expect(find.text('Aufräumen'), findsNothing);
    });

    testWidgets('the screen reader gets the original text as a heading', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpComponent(tester, const SectionLabel(text: 'Aufräumen'));

      expect(
        tester.getSemantics(find.text('AUFRÄUMEN')),
        isSemantics(label: 'Aufräumen', isHeader: true),
      );
      expect(find.semantics.byLabel('AUFRÄUMEN'), findsNothing);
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
