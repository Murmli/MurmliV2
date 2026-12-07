import 'package:app/app/ui_kit/components/notices/inline_notice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

void main() {
  group('InlineNotice', () {
    testWidgets('title and message form one node without a live region', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        const InlineNotice(
          icon: Icons.check_circle_rounded,
          title: 'Alles erledigt',
          message: 'Du hast alle Artikel abgehakt.',
        ),
      );

      expect(
        tester.getSemantics(
          find.descendant(
            of: find.byType(InlineNotice),
            matching: find.byType(MergeSemantics),
          ),
        ),
        isSemantics(
          label: 'Alles erledigt\nDu hast alle Artikel abgehakt.',
          isLiveRegion: false,
        ),
      );
      handle.dispose();
    });

    testWidgets('without a message only the title is shown', (tester) async {
      await pumpComponent(
        tester,
        const InlineNotice(
          icon: Icons.check_circle_rounded,
          title: 'Alles erledigt',
        ),
      );

      expect(find.text('Alles erledigt'), findsOneWidget);
      expect(find.byType(Text), findsOneWidget);
    });
  });
}
