import 'package:app/app/ui_kit/components/dialogs/slide_to_confirm.dart';
import 'package:app/app/ui_kit/components/dialogs/slide_to_confirm_dialog.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_dialog_host.dart';

void main() {
  group('showSlideToConfirmDialog', () {
    testWidgets('sliding to the end returns true', (tester) async {
      final result = showSlideToConfirmDialog(
        await pumpDialogHost(tester),
        icon: Symbols.delete_rounded,
        title: 'Titel',
        message: 'Text',
        cancelLabel: 'Abbrechen',
        slideLabel: 'Zum Löschen schieben',
      );
      await tester.pumpAndSettle();

      final sliderWidth = tester.getSize(find.byType(SlideToConfirm)).width;
      await tester.drag(find.byType(SlideToConfirm), Offset(sliderWidth, 0));
      await tester.pumpAndSettle();

      expect(await result, isTrue);
      expect(find.byType(SlideToConfirmDialog), findsNothing);
    });

    testWidgets('cancelling returns false', (tester) async {
      final result = showSlideToConfirmDialog(
        await pumpDialogHost(tester),
        icon: Symbols.delete_rounded,
        title: 'Titel',
        message: 'Text',
        cancelLabel: 'Abbrechen',
        slideLabel: 'Zum Löschen schieben',
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      expect(await result, isFalse);
    });

    testWidgets('tapping outside the dialog returns false', (tester) async {
      final result = showSlideToConfirmDialog(
        await pumpDialogHost(tester),
        icon: Symbols.delete_rounded,
        title: 'Titel',
        message: 'Text',
        cancelLabel: 'Abbrechen',
        slideLabel: 'Zum Löschen schieben',
      );
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(await result, isFalse);
    });

    testWidgets('confirm and cancel in one frame close only the dialog', (
      tester,
    ) async {
      final result = showSlideToConfirmDialog(
        await pumpDialogHost(tester),
        icon: Symbols.delete_rounded,
        title: 'Titel',
        message: 'Text',
        cancelLabel: 'Abbrechen',
        slideLabel: 'Zum Löschen schieben',
      );
      await tester.pumpAndSettle();
      final dialog = tester.widget<SlideToConfirmDialog>(
        find.byType(SlideToConfirmDialog),
      );

      dialog.onConfirmed();
      dialog.onCancel();
      await tester.pumpAndSettle();

      expect(await result, isTrue);
      expect(find.byType(Scaffold), findsOneWidget);
    });
  });
}
