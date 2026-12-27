import 'package:app/app/features/shopping_list/views/menus/shopping_debug_menu_section.dart';
import 'package:app/app/features/shopping_list/views/menus/shopping_list_menu_view.dart';
import 'package:app/app/ui_kit/components/count_badge.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

class _Calls {
  final List<String> names = [];

  VoidCallback record(String name) =>
      () => names.add(name);
}

Future<_Calls> _pump(
  WidgetTester tester, {
  String listName = 'Wocheneinkauf',
  int checkedItemCount = 2,
  int totalItemCount = 5,
  bool canShare = true,
  bool hasMembers = false,
  bool canDelete = true,
  bool withSampleItems = false,
}) async {
  tester.view
    ..physicalSize = const Size(800, 1400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = _Calls();
  await pumpView(
    tester,
    ShoppingListMenuView(
      listName: listName,
      checkedItemCount: checkedItemCount,
      totalItemCount: totalItemCount,
      onRemoveChecked: calls.record('removeChecked'),
      onClearList: calls.record('clearList'),
      onSortCategories: calls.record('sortCategories'),
      onRename: calls.record('rename'),
      onOpenSettings: calls.record('openSettings'),
      onShareList: canShare ? calls.record('shareList') : null,
      onOpenMembers: hasMembers ? calls.record('openMembers') : null,
      onDeleteList: canDelete ? calls.record('deleteList') : null,
      debugSection: withSampleItems
          ? ShoppingDebugMenuSection(
              onAddSampleItems: calls.record('addSampleItems'),
            )
          : null,
    ),
  );
  return calls;
}

Finder _entry(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(ListEntry));

Finder _badgeIn(String title) =>
    find.descendant(of: _entry(title), matching: find.byType(CountBadge));

bool _isEnabled(WidgetTester tester, String title) =>
    tester.widget<ListEntry>(_entry(title)).isEnabled;

void main() {
  group('ShoppingListMenuView groups', () {
    testWidgets('shows the groups in the decided order with every entry that '
        'removes data last', (tester) async {
      await _pump(tester);

      final titles = [
        'Liste',
        'Liste teilen',
        'Kategorien sortieren',
        'Umbenennen',
        'Entfernen',
        'Abgehakte entfernen',
        'Liste leeren',
        'Liste löschen',
        'App',
        'Einstellungen',
      ];
      final verticalPositions = [
        for (final title in titles) tester.getTopLeft(find.text(title)).dy,
      ];

      expect(verticalPositions, orderedEquals([...verticalPositions]..sort()));
      expect(find.text('Entwicklung'), findsNothing);
    });

    testWidgets('a shared list offers its members first, in place of sharing', (
      tester,
    ) async {
      final calls = await _pump(tester, canShare: false, hasMembers: true);

      expect(find.text('Liste teilen'), findsNothing);
      expect(
        tester.getTopLeft(find.text('Mitglieder')).dy,
        lessThan(tester.getTopLeft(find.text('Kategorien sortieren')).dy),
      );
      await tester.tap(find.text('Mitglieder'));
      expect(calls.names, ['openMembers']);
    });

    testWidgets('puts the development group after the app group', (
      tester,
    ) async {
      await _pump(tester, withSampleItems: true);

      expect(
        tester.getTopLeft(find.text('Entwicklung')).dy,
        greaterThan(tester.getTopLeft(find.text('Einstellungen')).dy),
      );
      expect(find.text('Beispielartikel hinzufügen'), findsOneWidget);
    });

    testWidgets('titles the sheet with the list name', (tester) async {
      await _pump(tester);

      expect(find.text('Wocheneinkauf'), findsOneWidget);
    });

    testWidgets('titles a list without a name Einkaufsliste', (tester) async {
      await _pump(tester, listName: '');

      expect(find.text('Einkaufsliste'), findsOneWidget);
    });

    testWidgets('shows a long name on at most two lines', (tester) async {
      final name = 'Wochenendeinkauf ' * 12;
      await _pump(tester, listName: name.trim());

      final title = tester.widget<Text>(find.text(name.trim()));
      expect(title.maxLines, 2);
      expect(title.overflow, TextOverflow.ellipsis);
    });
  });

  group('ShoppingListMenuView cleanup entries', () {
    testWidgets('disables removing checked items without checked items and '
        'shows no badge', (tester) async {
      final calls = await _pump(tester, checkedItemCount: 0);

      expect(_isEnabled(tester, 'Abgehakte entfernen'), isFalse);
      expect(_badgeIn('Abgehakte entfernen'), findsNothing);
      await tester.tap(find.text('Abgehakte entfernen'));
      await tester.pump();
      expect(calls.names, isEmpty);
    });

    testWidgets('disables clearing without items', (tester) async {
      final calls = await _pump(tester, checkedItemCount: 0, totalItemCount: 0);

      expect(_isEnabled(tester, 'Liste leeren'), isFalse);
      expect(_badgeIn('Liste leeren'), findsNothing);
      await tester.tap(find.text('Liste leeren'));
      await tester.pump();
      expect(calls.names, isEmpty);
    });

    testWidgets('shows the badges and announces the counts', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);

      expect(_isEnabled(tester, 'Abgehakte entfernen'), isTrue);
      expect(
        find.descendant(
          of: _badgeIn('Abgehakte entfernen'),
          matching: find.text('2'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: _badgeIn('Liste leeren'), matching: find.text('5')),
        findsOneWidget,
      );
      expect(
        tester.getSemantics(find.text('Abgehakte entfernen')),
        isSemantics(label: 'Abgehakte entfernen', value: '2 Artikel'),
      );
      handle.dispose();
    });

    testWidgets('announces a single item in the singular', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, checkedItemCount: 1, totalItemCount: 1);

      expect(tester.getSemantics(find.text('Liste leeren')).value, '1 Artikel');
      handle.dispose();
    });
  });

  group('ShoppingListMenuView list entries', () {
    testWidgets('leaves out deleting a foreign list', (tester) async {
      await _pump(tester, canDelete: false);

      expect(find.text('Liste löschen'), findsNothing);
      expect(find.text('Umbenennen'), findsOneWidget);
    });

    testWidgets('marks only removals without undo as destructive', (
      tester,
    ) async {
      await _pump(tester);

      expect(
        [
          for (final title in [
            'Abgehakte entfernen',
            'Liste leeren',
            'Liste löschen',
            'Kategorien sortieren',
          ])
            tester.widget<ListEntry>(_entry(title)).isDestructive,
        ],
        [false, true, true, false],
      );
    });
  });

  group('ShoppingListMenuView callbacks', () {
    const entries = {
      'Abgehakte entfernen': 'removeChecked',
      'Liste leeren': 'clearList',
      'Kategorien sortieren': 'sortCategories',
      'Umbenennen': 'rename',
      'Liste löschen': 'deleteList',
      'Einstellungen': 'openSettings',
      'Beispielartikel hinzufügen': 'addSampleItems',
    };
    for (final MapEntry(key: title, value: callback) in entries.entries) {
      testWidgets('$title calls only $callback once', (tester) async {
        final calls = await _pump(tester, withSampleItems: true);

        await tester.tap(find.text(title));

        expect(calls.names, [callback]);
      });
    }
  });
}
