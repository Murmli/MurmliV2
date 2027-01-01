import 'package:app/app/core/purchases/report/purchase_report_progress.dart';
import 'package:app/app/core/purchases/report/purchase_reporter_provider.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_result.dart';
import 'package:app/app/features/shopping_list/widgets/feedback/show_shopping_write_result.dart';
import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/account_statuses.dart';
import '../../../../../helpers/shopping_list/shopping_list_tab.dart';
import '../../../credits/widgets/subscription/subscription_test_setup.dart';

void main() {
  final translations = AppLocale.de.buildSync();
  final shoppingList = translations.shoppingList;

  Future<ProviderContainer> openTab(WidgetTester tester) async {
    final container = await openShoppingListTab(
      tester,
      overrides: [
        purchaseReporterProvider.overrideWith(
          () => RecordingPurchaseReporter(PurchaseReportProgress.none),
        ),
      ],
    );
    await createShoppingList(tester, container, 'Wocheneinkauf');
    await storeAccountStatus(tester, container, readOnlyStatus);
    return container;
  }

  void expectOnlyHint() {
    expect(
      find.descendant(
        of: find.byType(ConfirmationDialog),
        matching: find.text(translations.accountRestriction.titles.write),
      ),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsNothing);
  }

  testWidgets('a write the account may not make opens the hint instead of a '
      'message', (tester) async {
    await openTab(tester);
    final (context, _) = shoppingListScreenContext(tester);
    showShoppingWriteResult(
      ScaffoldMessenger.of(context),
      translations,
      const ShoppingWriteResult.accountMayNotWrite(),
    );
    await tester.pumpAndSettle();

    expectOnlyHint();
  });

  testWidgets('the reporter opens the hint after its widget is gone', (
    tester,
  ) async {
    await openTab(tester);
    await tester.tap(find.byTooltip(shoppingList.menu.tooltip));
    await tester.pumpAndSettle();
    final menuEntry = find.text(shoppingList.menu.rename);
    final menuContext = tester.element(menuEntry);
    final report = shoppingWriteReporter(menuContext);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(menuContext.mounted, isFalse);

    report(const ShoppingWriteResult.accountMayNotWrite());
    await tester.pumpAndSettle();

    expectOnlyHint();
  });
}
