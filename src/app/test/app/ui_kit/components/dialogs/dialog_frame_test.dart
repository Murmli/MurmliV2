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
      expect(find.byType(OutlinedButton), findsOneWidget);

      await pumpComponent(
        tester,
        DialogFrame(title: 'Titel', primaryAction: primaryAction),
      );

      expect(find.byType(OutlinedButton), findsNothing);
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
      expect(tester.getSize(find.byType(OutlinedButton)).height, 48);
    });
  });
}
