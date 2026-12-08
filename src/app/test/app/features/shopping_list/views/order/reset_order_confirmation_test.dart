import 'dart:async';

import 'package:app/app/features/shopping_list/views/order/reset_order_confirmation.dart';
import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/app/ui_kit/components/dialogs/dialog_frame.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<BuildContext> _pumpHost(WidgetTester tester) async {
  await tester.pumpWidget(
    TranslationProvider(
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: SizedBox()),
      ),
    ),
  );
  return tester.element(find.byType(Scaffold));
}

void main() {
  group('showResetOrderConfirmation', () {
    testWidgets('asks in the brand tone and not in red', (tester) async {
      unawaited(showResetOrderConfirmation(await _pumpHost(tester)));
      await tester.pumpAndSettle();

      expect(
        find.text('Standardreihenfolge wiederherstellen?'),
        findsOneWidget,
      );
      expect(
        find.text('Deine eigene Reihenfolge geht dabei verloren.'),
        findsOneWidget,
      );
      expect(find.text('Zurücksetzen'), findsOneWidget);
      expect(
        tester.widget<ConfirmationDialog>(find.byType(ConfirmationDialog)).tone,
        DialogTone.brand,
      );
    });

    testWidgets('confirming returns true', (tester) async {
      final result = showResetOrderConfirmation(await _pumpHost(tester));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Zurücksetzen'));
      await tester.pumpAndSettle();

      expect(await result, isTrue);
    });

    testWidgets('cancelling returns false', (tester) async {
      final result = showResetOrderConfirmation(await _pumpHost(tester));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      expect(await result, isFalse);
    });

    testWidgets('tapping the barrier returns false', (tester) async {
      final result = showResetOrderConfirmation(await _pumpHost(tester));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(await result, isFalse);
    });
  });
}
