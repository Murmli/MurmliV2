import 'dart:async';

import 'package:app/app/features/shopping_list/models/lists/shopping_list_choices.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/models/lists/vanished_shopping_list.dart';
import 'package:app/app/features/shopping_list/views/lists/shopping_list_switcher_view.dart';
import 'package:app/app/ui_kit/components/notices/inline_notice.dart';
import 'package:app/app/ui_kit/components/sheets/bottom_sheet_frame.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

const _windowHeight = 800.0;

ShoppingListSummary _list(
  String id,
  String name, {
  int openItemCount = 2,
  int itemCount = 2,
  bool isOwned = true,
  bool isShared = false,
}) => ShoppingListSummary(
  id: id,
  name: name,
  openItemCount: openItemCount,
  itemCount: itemCount,
  isOwned: isOwned,
  isShared: isShared,
);

final _threeLists = [
  _list('wochenmarkt', 'Wochenmarkt', openItemCount: 0, itemCount: 0),
  _list('grillabend', 'Grillabend', openItemCount: 1, itemCount: 3),
  _list('picknick', 'Picknick', openItemCount: 7, itemCount: 7),
];

class _Calls {
  final opened = <String>[];
  final renamed = <String>[];
  int created = 0;
  int joined = 0;
  int closed = 0;
}

ShoppingListSwitcherView _view(
  _Calls calls, {
  List<ShoppingListSummary>? lists,
  String? openedListId = 'grillabend',
  bool canCreateList = true,
  bool isAtOwnListLimit = false,
  VanishedShoppingList? vanished,
  VoidCallback? onClosed,
}) => ShoppingListSwitcherView(
  choices: ShoppingListChoices(
    lists: lists ?? _threeLists,
    openedListId: openedListId,
    canCreateList: canCreateList,
    isAtOwnListLimit: isAtOwnListLimit,
  ),
  vanished: vanished,
  onOpenList: calls.opened.add,
  onRenameList: calls.renamed.add,
  onCreateList: () => calls.created++,
  onJoinList: () => calls.joined++,
  ownListLimit: 42,
  onClosed: onClosed ?? () => calls.closed++,
);

Future<_Calls> _pump(
  WidgetTester tester, {
  List<ShoppingListSummary>? lists,
  String? openedListId = 'grillabend',
  bool canCreateList = true,
  bool isAtOwnListLimit = false,
  VanishedShoppingList? vanished,
  double width = 800,
}) async {
  tester.view
    ..physicalSize = Size(width, _windowHeight)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final calls = _Calls();
  await pumpView(
    tester,
    _view(
      calls,
      lists: lists,
      openedListId: openedListId,
      canCreateList: canCreateList,
      isAtOwnListLimit: isAtOwnListLimit,
      vanished: vanished,
    ),
  );
  return calls;
}

Future<BuildContext> _pumpSheetHost(
  WidgetTester tester, {
  Size size = const Size(800, 1000),
  double textScale = 1,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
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

double _frameHeight(WidgetTester tester) =>
    tester.getSize(find.byType(BottomSheetFrame)).height;

Finder _tileFinderOf(String name) =>
    find.ancestor(of: find.text(name), matching: find.byType(ListTile));

Finder _pencilOf(String name) => find.byTooltip('„$name“ umbenennen');

FilledButton _createButton(WidgetTester tester) => tester.widget<FilledButton>(
  find.ancestor(
    of: find.text('Neue Liste'),
    matching: find.byWidgetPredicate((widget) => widget is FilledButton),
  ),
);

void main() {
  group('ShoppingListSwitcherView rows', () {
    testWidgets('shows name and open item count of every list', (tester) async {
      await _pump(tester);

      expect(find.text('Wochenmarkt'), findsOneWidget);
      expect(find.text('Leer'), findsOneWidget);
      expect(find.text('Grillabend'), findsOneWidget);
      expect(find.text('1 offen'), findsOneWidget);
      expect(find.text('Picknick'), findsOneWidget);
      expect(find.text('7 offen'), findsOneWidget);
    });

    testWidgets('highlights only the opened list without a check mark and '
        'marks it as selected with the value', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester);

      expect(
        tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((tile) => tile.selected),
        [false, true, false],
      );
      expect(find.byIcon(Symbols.check_rounded), findsNothing);
      expect(
        tester.getSemantics(_tileFinderOf('Grillabend')),
        isSemantics(isSelected: true, value: 'geöffnet'),
      );
      expect(find.semantics.byValue('geöffnet'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('without an opened list no row is selected', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(tester, openedListId: null);

      expect(
        tester
            .widgetList<ListTile>(find.byType(ListTile))
            .where((tile) => tile.selected),
        isEmpty,
      );
      expect(find.semantics.byValue('geöffnet'), findsNothing);
      handle.dispose();
    });

    testWidgets('shows no icon in front of a list', (tester) async {
      await _pump(tester);

      for (final list in _threeLists) {
        final icons = find.descendant(
          of: _tileFinderOf(list.name),
          matching: find.byType(Icon),
        );
        expect(icons, findsWidgets);
        for (var index = 0; index < icons.evaluate().length; index++) {
          expect(
            tester.getRect(icons.at(index)).left,
            greaterThan(tester.getRect(find.text(list.name)).right),
          );
        }
      }
      expect(
        tester.getRect(find.text('Grillabend')).left,
        greaterThan(tester.getRect(_tileFinderOf('Grillabend')).left),
      );
    });

    testWidgets('marks only a shared list and announces it, also while it is '
        'opened', (tester) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        lists: [
          _list('grillabend', 'Grillabend', isShared: true),
          _list('picknick', 'Picknick'),
        ],
      );

      expect(find.byIcon(Symbols.group_rounded), findsOneWidget);
      expect(
        tester.getSemantics(_tileFinderOf('Grillabend')),
        isSemantics(label: 'Grillabend\ngeteilt\n2 offen', value: 'geöffnet'),
      );
      expect(
        tester.getSemantics(_tileFinderOf('Picknick')).label,
        isNot(contains('geteilt')),
      );
      handle.dispose();
    });

    testWidgets('shows the default name for an unnamed list', (tester) async {
      await _pump(tester, lists: [_list('unnamed', '')]);

      expect(find.text('Einkaufsliste'), findsOneWidget);
      expect(_pencilOf('Einkaufsliste'), findsOneWidget);
    });

    testWidgets('lets a long name grow the row and cuts nothing', (
      tester,
    ) async {
      final name = List.filled(20, 'Wochenmarkt').join(' ').substring(0, 100);
      await _pump(
        tester,
        lists: [_list('long', name, openItemCount: 1)],
        width: 360,
      );

      expect(find.text(name), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.text(name)).height,
        greaterThan(tester.getSize(find.text('1 offen')).height * 2),
      );
    });

    testWidgets('puts a divider between rows and none before the first', (
      tester,
    ) async {
      await _pump(tester);

      expect(find.byType(Divider), findsNWidgets(2));
    });

    testWidgets('shows only the title and both actions without lists', (
      tester,
    ) async {
      await _pump(tester, lists: const [], openedListId: null);

      expect(find.byType(ListTile), findsNothing);
      expect(find.text('Deine Listen'), findsOneWidget);
      expect(find.text('Neue Liste'), findsOneWidget);
      expect(find.text('Liste beitreten'), findsOneWidget);
      expect(find.byType(InlineNotice), findsNothing);
    });
  });

  group('ShoppingListSwitcherView callbacks', () {
    testWidgets('tapping a row opens exactly that list', (tester) async {
      final calls = await _pump(tester);

      await tester.tap(find.text('Picknick'));

      expect(calls.opened, ['picknick']);
      expect(calls.renamed, isEmpty);
    });

    testWidgets('the pencil renames exactly its list without opening it', (
      tester,
    ) async {
      final calls = await _pump(tester);

      await tester.tap(_pencilOf('Picknick'));

      expect(calls.renamed, ['picknick']);
      expect(calls.opened, isEmpty);
    });

    testWidgets('the action calls onCreateList once', (tester) async {
      final calls = await _pump(tester);

      await tester.tap(find.text('Neue Liste'));

      expect(calls.created, 1);
    });

    testWidgets('a disabled action does nothing and names the limit below '
        'it', (tester) async {
      final calls = await _pump(
        tester,
        canCreateList: false,
        isAtOwnListLimit: true,
      );

      expect(_createButton(tester).onPressed, isNull);
      await tester.tap(find.text('Neue Liste'), warnIfMissed: false);
      expect(calls.created, 0);
      final hint = find.text(
        'Höchstens 42 eigene Listen. Lösche eine, um eine neue anzulegen.',
      );
      expect(hint, findsOneWidget);
      expect(
        tester.getRect(hint).top,
        greaterThan(tester.getRect(find.text('Neue Liste')).bottom),
      );
    });

    testWidgets(
      'while the lists are unavailable the action is disabled without a limit hint',
      (tester) async {
        final calls = await _pump(tester, canCreateList: false);

        expect(_createButton(tester).onPressed, isNull);
        await tester.tap(find.text('Neue Liste'), warnIfMissed: false);
        expect(calls.created, 0);
        expect(find.textContaining('Höchstens'), findsNothing);
      },
    );

    testWidgets('joining stays possible at the limit of own lists, below its '
        'hint', (tester) async {
      final calls = await _pump(
        tester,
        canCreateList: false,
        isAtOwnListLimit: true,
      );

      await tester.tap(find.text('Liste beitreten'));

      expect(calls.joined, 1);
      expect(calls.created, 0);
      expect(
        tester.getRect(find.text('Liste beitreten')).top,
        greaterThan(tester.getRect(find.textContaining('Höchstens')).bottom),
      );
    });

    testWidgets('an enabled action shows no limit hint', (tester) async {
      await _pump(tester);

      expect(find.textContaining('Höchstens'), findsNothing);
    });
  });

  group('ShoppingListSwitcherView height', () {
    final manyLists = [
      for (var index = 0; index < 42; index++)
        _list('list-$index', 'Liste $index'),
    ];

    testWidgets('starts at most at 0.6 of the window height and scrolls', (
      tester,
    ) async {
      await _pump(tester, lists: manyLists, openedListId: null);

      expect(_frameHeight(tester), lessThanOrEqualTo(_windowHeight * 0.6));
      expect(find.text('Liste 41').hitTestable(), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Liste 41'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Liste 41').hitTestable(), findsOneWidget);
      expect(find.text('Neue Liste').hitTestable(), findsOneWidget);
      expect(find.text('Deine Listen').hitTestable(), findsOneWidget);
    });
  });

  group('ShoppingListSwitcherView in a small window', () {
    for (final (size, textScale) in const [
      (Size(320, 568), 2.0),
      (Size(375, 667), 1.5),
      (Size(667, 375), 1.0),
      (Size(667, 375), 2.0),
      (Size(568, 320), 2.0),
    ]) {
      testWidgets('of ${size.width} x ${size.height} at text scale $textScale '
          'reaches every list and both actions', (tester) async {
        final calls = _Calls();
        final host = await _pumpSheetHost(
          tester,
          size: size,
          textScale: textScale,
        );
        unawaited(
          showAppBottomSheet<void>(
            host,
            builder: (_, _) => _view(calls, isAtOwnListLimit: true),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        for (final text in ['Wochenmarkt', 'Neue Liste', 'Liste beitreten']) {
          await tester.ensureVisible(find.text(text));
          await tester.pumpAndSettle();
          await tester.tap(find.text(text));
        }

        expect(calls.opened, ['wochenmarkt']);
        expect(calls.created, 1);
        expect(calls.joined, 1);
      });
    }
  });

  group('ShoppingListSwitcherView vanished notice', () {
    testWidgets('shows the name of the vanished list as a live region', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await _pump(
        tester,
        vanished: const VanishedShoppingList(
          listId: 'gone',
          listName: 'Grillabend bei Anna',
        ),
      );

      expect(find.byType(InlineNotice), findsOneWidget);
      expect(
        tester.getSemantics(
          find.descendant(
            of: find.byType(InlineNotice),
            matching: find.byType(MergeSemantics),
          ),
        ),
        isSemantics(
          label: '„Grillabend bei Anna“ gibt es nicht mehr.',
          isLiveRegion: true,
        ),
      );
      expect(find.byIcon(Symbols.close_rounded), findsNothing);
      handle.dispose();
    });

    testWidgets('names an unnamed vanished list by the default name', (
      tester,
    ) async {
      await _pump(
        tester,
        vanished: const VanishedShoppingList(listId: 'gone', listName: ''),
      );

      expect(find.text('„Einkaufsliste“ gibt es nicht mehr.'), findsOneWidget);
    });

    testWidgets('shows no notice without a vanished list', (tester) async {
      await _pump(tester);

      expect(find.byType(InlineNotice), findsNothing);
    });
  });

  group('ShoppingListSwitcherView onClosed', () {
    const vanished = VanishedShoppingList(listId: 'gone', listName: 'Weg');

    Future<_Calls> pumpRemovable(
      WidgetTester tester,
      ValueNotifier<bool> visible, {
      VanishedShoppingList? vanishedList,
      ValueNotifier<int>? observedState,
    }) async {
      final calls = _Calls();
      final switcher = _view(
        calls,
        vanished: vanishedList,
        onClosed: () {
          calls.closed++;
          observedState?.value++;
        },
      );
      Widget host(Widget child) => ValueListenableBuilder<bool>(
        valueListenable: visible,
        builder: (context, isVisible, _) =>
            isVisible ? child : const SizedBox(),
      );
      await pumpView(
        tester,
        observedState == null
            ? host(switcher)
            : ValueListenableBuilder<int>(
                valueListenable: observedState,
                builder: (context, count, _) =>
                    Column(children: [Text('count $count'), host(switcher)]),
              ),
      );
      return calls;
    }

    testWidgets('runs once after the view left the tree', (tester) async {
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      final calls = await pumpRemovable(
        tester,
        visible,
        vanishedList: vanished,
      );
      expect(calls.closed, 0);

      visible.value = false;
      await tester.pump();
      await tester.pump();

      expect(calls.closed, 1);
    });

    testWidgets('lets the host set observed state in the callback', (
      tester,
    ) async {
      final visible = ValueNotifier(true);
      final observedState = ValueNotifier(0);
      addTearDown(visible.dispose);
      addTearDown(observedState.dispose);
      final calls = await pumpRemovable(
        tester,
        visible,
        vanishedList: vanished,
        observedState: observedState,
      );

      visible.value = false;
      await tester.pump();
      await tester.pump();

      expect(tester.takeException(), isNull);
      expect(calls.closed, 1);
      expect(find.text('count 1'), findsOneWidget);
    });

    testWidgets('never runs without a vanished list', (tester) async {
      final visible = ValueNotifier(true);
      addTearDown(visible.dispose);
      final calls = await pumpRemovable(tester, visible);

      visible.value = false;
      await tester.pump();
      await tester.pump();

      expect(calls.closed, 0);
    });

    testWidgets('does not run while the view stays and rebuilds', (
      tester,
    ) async {
      final calls = await _pump(tester, vanished: vanished);
      await pumpView(tester, _view(calls, vanished: vanished));
      await tester.pump();

      expect(calls.closed, 0);
    });

    testWidgets('runs once when a sheet closes through the opened list', (
      tester,
    ) async {
      final calls = _Calls();
      unawaited(
        showAppBottomSheet<String>(
          await _pumpSheetHost(tester),
          builder: (context, close) => ShoppingListSwitcherView(
            choices: ShoppingListChoices(
              lists: _threeLists,
              openedListId: null,
              canCreateList: true,
              isAtOwnListLimit: false,
            ),
            vanished: vanished,
            onOpenList: close,
            onRenameList: calls.renamed.add,
            onCreateList: () => calls.created++,
            onJoinList: () => calls.joined++,
            ownListLimit: 42,
            onClosed: () => calls.closed++,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(calls.closed, 0);

      await tester.tap(find.text('Picknick'));
      await tester.pumpAndSettle();

      expect(calls.closed, 1);
      expect(find.byType(ShoppingListSwitcherView), findsNothing);
    });

    testWidgets('runs once when the scrim closes the sheet', (tester) async {
      final calls = _Calls();
      unawaited(
        showAppBottomSheet<String>(
          await _pumpSheetHost(tester),
          builder: (context, close) => _view(calls, vanished: vanished),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(calls.closed, 1);
    });
  });
}
