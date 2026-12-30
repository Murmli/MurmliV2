import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_dialog_host.dart';

void main() {
  group('showConfirmationDialog', () {
    testWidgets('confirming returns true', (tester) async {
      final result = showConfirmationDialog(
        await pumpDialogHost(tester),
        icon: Symbols.logout_rounded,
        title: 'Titel',
        message: 'Text',
        cancelLabel: 'Abbrechen',
        confirmLabel: 'Bestätigen',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Bestätigen'));
      await tester.pumpAndSettle();

      expect(await result, isTrue);
      expect(find.byType(ConfirmationDialog), findsNothing);
    });

    testWidgets('cancelling returns false', (tester) async {
      final result = showConfirmationDialog(
        await pumpDialogHost(tester),
        icon: Symbols.logout_rounded,
        title: 'Titel',
        message: 'Text',
        cancelLabel: 'Abbrechen',
        confirmLabel: 'Bestätigen',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      expect(await result, isFalse);
    });

    testWidgets('tapping outside the dialog returns false', (tester) async {
      final result = showConfirmationDialog(
        await pumpDialogHost(tester),
        icon: Symbols.logout_rounded,
        title: 'Titel',
        message: 'Text',
        cancelLabel: 'Abbrechen',
        confirmLabel: 'Bestätigen',
      );
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(await result, isFalse);
    });

    testWidgets('confirm and cancel in one frame close only the dialog', (
      tester,
    ) async {
      final result = showConfirmationDialog(
        await pumpDialogHost(tester),
        icon: Symbols.logout_rounded,
        title: 'Titel',
        message: 'Text',
        cancelLabel: 'Abbrechen',
        confirmLabel: 'Bestätigen',
      );
      await tester.pumpAndSettle();
      final dialog = tester.widget<ConfirmationDialog>(
        find.byType(ConfirmationDialog),
      );

      dialog.onConfirm();
      dialog.onCancel();
      await tester.pumpAndSettle();

      expect(await result, isTrue);
      expect(find.byType(Scaffold), findsOneWidget);
    });

    testWidgets('cancel and confirm in one frame close only the dialog', (
      tester,
    ) async {
      final result = showConfirmationDialog(
        await pumpDialogHost(tester),
        icon: Symbols.logout_rounded,
        title: 'Titel',
        message: 'Text',
        cancelLabel: 'Abbrechen',
        confirmLabel: 'Bestätigen',
      );
      await tester.pumpAndSettle();
      final dialog = tester.widget<ConfirmationDialog>(
        find.byType(ConfirmationDialog),
      );

      dialog.onCancel();
      dialog.onConfirm();
      await tester.pumpAndSettle();

      expect(await result, isFalse);
      expect(find.byType(Scaffold), findsOneWidget);
    });
  });
}
