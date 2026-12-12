import 'package:app/app/features/shopping_list/models/lists/vanished_shopping_list.dart';
import 'package:app/app/features/shopping_list/views/lists/shopping_list_switcher_view.dart';
import 'package:app/app/ui_kit/components/notices/inline_notice.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/sheet_preview.dart';
import 'package:murmli_widgetbook/support/shopping_list/list_switcher_demo.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_list_choices.dart';

Future<void> _pump(WidgetTester tester, Widget content) async {
  tester.view
    ..physicalSize = const Size(800, 1600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    TranslationProvider(
      child: MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(body: content),
      ),
    ),
  );
}

Future<void> _pumpSwitcher(WidgetTester tester) => _pump(
  tester,
  ListSwitcherDemo(initialChoices: sampleListChoices(fiveSampleLists())),
);

Finder _pencilOf(String name) => find.byTooltip('„$name“ umbenennen');

void main() {
  group('SheetPreview', () {
    Widget preview() => SheetPreview(
      builder: (context, close) =>
          TextButton(onPressed: () => close(null), child: const Text('Inhalt')),
    );

    testWidgets('shows its content inline', (tester) async {
      await _pump(tester, preview());

      expect(find.text('Inhalt'), findsOneWidget);
      expect(find.text('Open as sheet'), findsOneWidget);
    });

    testWidgets('opens a second instance as a sheet above and closes it '
        'while the inline one stays', (tester) async {
      await _pump(tester, preview());

      await tester.tap(find.text('Open as sheet'));
      await tester.pumpAndSettle();

      expect(find.text('Inhalt'), findsNWidgets(2));
      expect(find.byType(BottomSheet), findsOneWidget);

      await tester.tap(find.text('Inhalt').last);
      await tester.pumpAndSettle();

      expect(find.text('Inhalt'), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
    });
  });

  group('ListSwitcherDemo', () {
    testWidgets('renaming a list through the pencil and the dialog shows the '
        'new name in the row', (tester) async {
      await _pumpSwitcher(tester);

      await tester.tap(_pencilOf('Wochenmarkt'));
      await tester.pumpAndSettle();
      expect(find.text('Liste umbenennen'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Hofladen');
      await tester.pump();
      await tester.tap(find.text('Speichern'));
      await tester.pumpAndSettle();

      expect(find.text('Hofladen'), findsOneWidget);
      expect(find.text('Wochenmarkt'), findsNothing);
      expect(_pencilOf('Hofladen'), findsOneWidget);
    });

    testWidgets('creating a list appends it with nothing open', (tester) async {
      await _pumpSwitcher(tester);

      await tester.tap(find.text('Neue Liste'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Teezeit');
      await tester.pump();
      await tester.tap(find.text('Anlegen'));
      await tester.pumpAndSettle();

      expect(find.text('Teezeit'), findsOneWidget);
      expect(find.text('Nichts offen'), findsNWidgets(2));
    });

    testWidgets('opening a list in the sheet moves the check in the inline '
        'instance too', (tester) async {
      await _pumpSwitcher(tester);

      await tester.tap(find.text('Open as sheet'));
      await tester.pumpAndSettle();
      expect(find.byType(ShoppingListSwitcherView), findsNWidgets(2));
      await tester.tap(find.text('Wocheneinkauf').last);
      await tester.pumpAndSettle();

      expect(find.byType(ShoppingListSwitcherView), findsOneWidget);
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.text('Wocheneinkauf'),
            matching: find.byType(ListTile),
          ),
          matching: find.byIcon(Symbols.check_rounded),
        ),
        findsOneWidget,
      );
    });

    testWidgets('closing the sheet acknowledges the vanished notice in the '
        'inline instance', (tester) async {
      await _pump(
        tester,
        ListSwitcherDemo(
          initialChoices: sampleListChoices(
            fiveSampleLists(),
            openedIndex: null,
          ),
          vanished: const VanishedShoppingList(
            listId: 'gone',
            listName: 'Grillabend bei Anna',
          ),
        ),
      );
      expect(find.byType(InlineNotice), findsOneWidget);

      await tester.tap(find.text('Open as sheet'));
      await tester.pumpAndSettle();
      expect(find.byType(InlineNotice), findsNWidgets(2));
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(find.byType(InlineNotice), findsNothing);
    });

    testWidgets('leaving the demo while the vanished notice is shown does not '
        'notify the disposed state', (tester) async {
      await _pump(
        tester,
        ListSwitcherDemo(
          initialChoices: sampleListChoices(
            fiveSampleLists(),
            openedIndex: null,
          ),
          vanished: const VanishedShoppingList(
            listId: 'gone',
            listName: 'Grillabend bei Anna',
          ),
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('Elsewhere'))),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
    });
  });
}
