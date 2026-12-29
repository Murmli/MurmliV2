import 'dart:async';

import 'package:app/app/ui_kit/components/dialogs/message_dialog.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_dialog_host.dart';

void main() {
  group('MessageDialog', () {
    testWidgets('tapping the confirm label closes the dialog', (tester) async {
      final result = showMessageDialog(
        await pumpDialogHost(tester),
        icon: Symbols.error_rounded,
        title: 'Titel',
        message: 'Text',
        confirmLabel: 'Verstanden',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Verstanden'));
      await tester.pumpAndSettle();

      await result;
      expect(find.byType(MessageDialog), findsNothing);
    });

    testWidgets('shows the content passed to it inside the dialog', (
      tester,
    ) async {
      unawaited(
        showMessageDialog(
          await pumpDialogHost(tester),
          icon: Symbols.error_rounded,
          title: 'Titel',
          message: 'Text',
          confirmLabel: 'Verstanden',
          content: const Text('Inhalt'),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(MessageDialog),
          matching: find.text('Inhalt'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('confirming twice in one frame closes only the dialog', (
      tester,
    ) async {
      final result = showMessageDialog(
        await pumpDialogHost(tester),
        icon: Symbols.error_rounded,
        title: 'Titel',
        message: 'Text',
        confirmLabel: 'Verstanden',
      );
      await tester.pumpAndSettle();
      final dialog = tester.widget<MessageDialog>(find.byType(MessageDialog));

      dialog.onConfirm();
      dialog.onConfirm();
      await tester.pumpAndSettle();

      await result;
      expect(find.byType(Scaffold), findsOneWidget);
    });
  });
}
