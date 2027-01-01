import 'package:app/app/ui_kit/components/dialogs/dialog_frame.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

void main() {
  group('DialogFrame', () {
    testWidgets('tapping the cancel label calls onCancel once', (tester) async {
      var cancelCalls = 0;
      await pumpComponent(
        tester,
        DialogFrame(
          title: 'Titel',
          primaryAction: FilledButton(
            onPressed: () {},
            child: const Text('Bestätigen'),
          ),
          cancelLabel: 'Abbrechen',
          onCancel: () => cancelCalls++,
        ),
      );

      await tester.tap(find.text('Abbrechen'));

      expect(cancelCalls, 1);
    });

    testWidgets('the cancel action is offered only with a cancel label', (
      tester,
    ) async {
      final primaryAction = FilledButton(
        onPressed: () {},
        child: const Text('Bestätigen'),
      );
      await pumpComponent(
        tester,
        DialogFrame(
          title: 'Titel',
          primaryAction: primaryAction,
          cancelLabel: 'Abbrechen',
          onCancel: () {},
        ),
      );
      expect(find.byType(TextButton), findsOneWidget);

      await pumpComponent(
        tester,
        DialogFrame(title: 'Titel', primaryAction: primaryAction),
      );

      expect(find.byType(TextButton), findsNothing);
    });

    testWidgets('both actions of a dialog are 48 high', (tester) async {
      await pumpComponent(
        tester,
        DialogFrame(
          title: 'Titel',
          primaryAction: FilledButton(
            onPressed: () {},
            child: const Text('Bestätigen'),
          ),
          cancelLabel: 'Abbrechen',
          onCancel: () {},
        ),
      );

      expect(tester.getSize(find.byType(FilledButton)).height, 48);
      expect(tester.getSize(find.byType(TextButton)).height, 48);
    });

    testWidgets(
      'a secondary action sits between the other two, calls only its own '
      'callback and is 48 high',
      (tester) async {
        var primaryCalls = 0;
        var secondaryCalls = 0;
        var cancelCalls = 0;
        await pumpComponent(
          tester,
          DialogFrame(
            title: 'Titel',
            primaryAction: FilledButton(
              onPressed: () => primaryCalls++,
              child: const Text('Bestätigen'),
            ),
            secondaryAction: OutlinedButton(
              onPressed: () => secondaryCalls++,
              child: const Text('Weiter'),
            ),
            cancelLabel: 'Abbrechen',
            onCancel: () => cancelCalls++,
          ),
        );

        await tester.tap(find.byType(OutlinedButton));

        expect((primaryCalls, secondaryCalls, cancelCalls), (0, 1, 0));
        expect(tester.getSize(find.byType(OutlinedButton)).height, 48);
        expect(
          tester.getCenter(find.byType(OutlinedButton)).dy,
          inExclusiveRange(
            tester.getCenter(find.byType(FilledButton)).dy,
            tester.getCenter(find.byType(TextButton)).dy,
          ),
        );
      },
    );
  });
}
