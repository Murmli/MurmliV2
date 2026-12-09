import 'dart:async';

import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/providers/lists/shopping_list_repository_provider.dart';
import 'package:app/app/features/shopping_list/widgets/dialogs/shopping_list_dialogs.dart';
import 'package:app/app/ui_kit/components/dialogs/text_input_dialog.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/shopping_list/shopping_list_tab.dart';

void main() {
  final shoppingList = AppLocale.de.buildSync().shoppingList;

  group('openRenameShoppingListDialog', () {
    testWidgets(
      'a rename of a list deleted while the dialog is open closes the dialog without a message',
      (tester) async {
        final container = await openShoppingListTab(tester);
        final alphaId = await createShoppingList(tester, container, 'Alpha');
        final betaId = await createShoppingList(tester, container, 'Beta');
        final (context, ref) = shoppingListScreenContext(tester);
        unawaited(
          openRenameShoppingListDialog(
            context,
            ref,
            listId: betaId,
            currentName: 'Beta',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TextInputDialog), findsOneWidget);
        await tester.runAsync(
          () =>
              container.read(shoppingListRepositoryProvider).deleteList(betaId),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.descendant(
            of: find.byType(TextInputDialog),
            matching: find.byType(TextField),
          ),
          'Delta',
        );
        await tester.pump();
        await tester.tap(
          find.widgetWithText(
            FilledButton,
            shoppingList.lists.renameDialog.confirm,
          ),
        );
        await settleShoppingWrite(tester);

        expect(find.byType(TextInputDialog), findsNothing);
        expect(find.byType(SnackBar), findsNothing);
        final lists = await tester.runAsync(
          () =>
              container.read(shoppingListRepositoryProvider).watchLists().first,
        );
        expect([for (final list in lists!) list.name], ['Alpha']);
        expect(container.read(openedShoppingListProvider).listId, alphaId);
      },
    );
  });
}
