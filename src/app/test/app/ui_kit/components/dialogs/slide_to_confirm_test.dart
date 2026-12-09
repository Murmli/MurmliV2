import 'package:app/app/ui_kit/components/dialogs/slide_to_confirm.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

void main() {
  group('SlideToConfirm', () {
    testWidgets('dragging the whole track confirms once', (tester) async {
      var confirmCount = 0;
      await pumpComponent(
        tester,
        SlideToConfirm(
          label: 'Zum Löschen schieben',
          onConfirmed: () => confirmCount++,
        ),
      );

      final width = tester.getSize(find.byType(SlideToConfirm)).width;
      await tester.drag(find.byType(SlideToConfirm), Offset(width, 0));
      await tester.pumpAndSettle();

      expect(confirmCount, 1);
    });

    testWidgets('releasing a partial drag confirms nothing', (tester) async {
      var confirmCount = 0;
      await pumpComponent(
        tester,
        SlideToConfirm(
          label: 'Zum Löschen schieben',
          onConfirmed: () => confirmCount++,
        ),
      );

      final width = tester.getSize(find.byType(SlideToConfirm)).width;
      await tester.drag(find.byType(SlideToConfirm), Offset(width / 3, 0));
      await tester.pumpAndSettle();

      expect(confirmCount, 0);
    });

    testWidgets('a tap through the screen reader confirms only once', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      var confirmCount = 0;
      await pumpComponent(
        tester,
        SlideToConfirm(
          label: 'Zum Löschen schieben',
          onConfirmed: () => confirmCount++,
        ),
      );

      tester.semantics.tap(find.semantics.byLabel('Zum Löschen schieben'));
      await tester.pumpAndSettle();
      tester.semantics.tap(find.semantics.byLabel('Zum Löschen schieben'));
      await tester.pumpAndSettle();
      final width = tester.getSize(find.byType(SlideToConfirm)).width;
      await tester.drag(find.byType(SlideToConfirm), Offset(width, 0));
      await tester.pumpAndSettle();

      expect(confirmCount, 1);
      semanticsHandle.dispose();
    });

    testWidgets('slide to confirm is 56 high', (tester) async {
      await pumpComponent(
        tester,
        SlideToConfirm(label: 'Zum Löschen schieben', onConfirmed: () {}),
      );

      expect(tester.getSize(find.byType(SlideToConfirm)).height, 56);
    });

    testWidgets('under right to left the drag towards the start confirms', (
      tester,
    ) async {
      var confirmCount = 0;
      await pumpComponent(
        tester,
        Directionality(
          textDirection: TextDirection.rtl,
          child: SlideToConfirm(
            label: 'Zum Löschen schieben',
            onConfirmed: () => confirmCount++,
          ),
        ),
      );

      final width = tester.getSize(find.byType(SlideToConfirm)).width;
      await tester.drag(find.byType(SlideToConfirm), Offset(-width, 0));
      await tester.pumpAndSettle();

      expect(confirmCount, 1);
    });
  });
}
