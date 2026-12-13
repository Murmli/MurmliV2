import 'package:app/app/features/shopping_list/views/lists/shopping_list_name_dialog.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<Future<String?>> _open(
  WidgetTester tester, {
  required ShoppingListNameDialogKind kind,
  String initialName = '',
}) async {
  await tester.pumpWidget(
    TranslationProvider(
      child: MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(body: SizedBox()),
      ),
    ),
  );
  final result = showShoppingListNameDialog(
    tester.element(find.byType(Scaffold)),
    kind: kind,
    initialName: initialName,
  );
  await tester.pumpAndSettle();
  return result;
}

FilledButton _confirmButton(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byType(FilledButton));

Future<void> _enterText(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pump();
}

String _fieldText(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField)).controller!.text;

void main() {
  group('showShoppingListNameDialog creating', () {
    testWidgets('shows title, hint and a confirm action that waits for a '
        'name', (tester) async {
      await _open(tester, kind: ShoppingListNameDialogKind.create);

      expect(find.text('Neue Liste'), findsOneWidget);
      expect(
        find.text('Den Namen kannst du später im Listenmenü ändern.'),
        findsOneWidget,
      );
      expect(find.text('Anlegen'), findsOneWidget);
      expect(_fieldText(tester), isEmpty);
      expect(_confirmButton(tester).onPressed, isNull);
    });

    testWidgets('returns the trimmed name', (tester) async {
      final result = await _open(
        tester,
        kind: ShoppingListNameDialogKind.create,
      );

      await _enterText(tester, '  Party  ');
      await tester.tap(find.text('Anlegen'));
      await tester.pumpAndSettle();

      expect(await result, 'Party');
    });

    testWidgets('keeps 100 of 150 entered letters', (tester) async {
      final result = await _open(
        tester,
        kind: ShoppingListNameDialogKind.create,
      );

      await _enterText(tester, 'a' * 150);
      expect(_fieldText(tester), 'a' * 100);
      await tester.tap(find.text('Anlegen'));
      await tester.pumpAndSettle();

      expect(await result, 'a' * 100);
    });

    testWidgets('cancel returns null', (tester) async {
      final result = await _open(
        tester,
        kind: ShoppingListNameDialogKind.create,
      );

      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      expect(await result, isNull);
    });
  });

  group('showShoppingListNameDialog renaming', () {
    testWidgets(
      'prefills the stored name, shows no hint and waits for a change',
      (tester) async {
        await _open(
          tester,
          kind: ShoppingListNameDialogKind.rename,
          initialName: 'Grillabend',
        );

        expect(find.text('Liste umbenennen'), findsOneWidget);
        expect(_fieldText(tester), 'Grillabend');
        expect(find.text('Speichern'), findsOneWidget);
        expect(
          find.text('Den Namen kannst du später im Listenmenü ändern.'),
          findsNothing,
        );
        expect(_confirmButton(tester).onPressed, isNull);
      },
    );

    testWidgets('returns the changed name', (tester) async {
      final result = await _open(
        tester,
        kind: ShoppingListNameDialogKind.rename,
        initialName: 'Grillabend',
      );

      await _enterText(tester, 'Gartenfest');
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(await result, 'Gartenfest');
    });
  });
}
