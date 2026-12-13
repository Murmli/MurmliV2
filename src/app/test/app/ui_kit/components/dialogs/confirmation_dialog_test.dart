import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';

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
  });
}
