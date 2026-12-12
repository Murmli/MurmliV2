import 'dart:async';

import 'package:app/app/features/shopping_list/models/screen/cleanup_preview.dart';
import 'package:app/app/features/shopping_list/models/screen/cleanup_scope.dart';
import 'package:app/app/features/shopping_list/views/menus/cleanup_confirmation.dart';
import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/app/ui_kit/components/dialogs/dialog_frame.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _german = AppLocale.de.buildSync();
late final Translations _english;

CleanupPreview _preview(
  CleanupScope scope, {
  required int count,
  List<String> names = const [],
}) => CleanupPreview(
  listId: 'list',
  scope: scope,
  itemIds: [for (var index = 0; index < count; index++) 'item$index'],
  names: names,
);

const _irreversible = 'Das lässt sich nicht rückgängig machen.';

Future<BuildContext> _pumpHost(WidgetTester tester) async {
  tester.view
    ..physicalSize = const Size(800, 1400)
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

void main() {
  setUpAll(() async => _english = await AppLocale.en.build());

  group('cleanup confirmation texts for checked items', () {
    test('names one item in the singular', () {
      final preview = _preview(
        CleanupScope.checkedOnly,
        count: 1,
        names: ['Milch'],
      );

      expect(
        cleanupConfirmationTitle(_german, preview),
        '1 abgehakten Artikel entfernen?',
      );
      expect(
        cleanupConfirmationMessage(_german, preview),
        'Milch wird entfernt. $_irreversible',
      );
      expect(
        cleanupConfirmationAction(_german, preview),
        '1 Artikel entfernen',
      );
    });

    test('joins two names with und', () {
      final preview = _preview(
        CleanupScope.checkedOnly,
        count: 2,
        names: ['Milch', 'Brot'],
      );

      expect(
        cleanupConfirmationTitle(_german, preview),
        '2 abgehakte Artikel entfernen?',
      );
      expect(
        cleanupConfirmationMessage(_german, preview),
        'Milch und Brot werden entfernt. $_irreversible',
      );
    });

    test('keeps the display order of three names', () {
      final preview = _preview(
        CleanupScope.checkedOnly,
        count: 3,
        names: ['Milch', 'Brot', 'Eier'],
      );

      expect(
        cleanupConfirmationMessage(_german, preview),
        'Milch, Brot und Eier werden entfernt. $_irreversible',
      );
    });

    test('names no item from four items on and states the count', () {
      final preview = _preview(CleanupScope.checkedOnly, count: 4);

      expect(
        cleanupConfirmationMessage(_german, preview),
        '4 abgehakte Artikel werden entfernt. $_irreversible',
      );
      expect(
        cleanupConfirmationAction(_german, preview),
        '4 Artikel entfernen',
      );
    });

    test('does not shorten a long name', () {
      final name = 'Süßkartoffeln ' * 20;
      final preview = _preview(
        CleanupScope.checkedOnly,
        count: 1,
        names: [name],
      );

      expect(
        cleanupConfirmationMessage(_german, preview),
        '$name wird entfernt. $_irreversible',
      );
    });

    test('reads in English', () {
      final preview = _preview(
        CleanupScope.checkedOnly,
        count: 2,
        names: ['Milk', 'Bread'],
      );

      expect(
        cleanupConfirmationTitle(_english, preview),
        'Remove 2 checked items?',
      );
      expect(
        cleanupConfirmationMessage(_english, preview),
        "Milk and Bread will be removed. This can't be undone.",
      );
      expect(cleanupConfirmationAction(_english, preview), 'Remove 2 items');
    });
  });

  group('cleanup confirmation texts for clearing the list', () {
    test('titles the confirmation Liste leeren', () {
      final preview = _preview(CleanupScope.all, count: 2, names: ['a', 'b']);

      expect(cleanupConfirmationTitle(_german, preview), 'Liste leeren?');
    });

    test('says that open items go too for several names', () {
      final preview = _preview(
        CleanupScope.all,
        count: 2,
        names: ['Milch', 'Brot'],
      );

      expect(
        cleanupConfirmationMessage(_german, preview),
        'Milch und Brot werden entfernt, auch die offenen. $_irreversible',
      );
    });

    test('names one item in the singular', () {
      final preview = _preview(CleanupScope.all, count: 1, names: ['Milch']);

      expect(
        cleanupConfirmationMessage(_german, preview),
        'Milch wird entfernt. $_irreversible',
      );
    });

    test('states the count from four items on', () {
      final preview = _preview(CleanupScope.all, count: 6);

      expect(
        cleanupConfirmationMessage(_german, preview),
        'Alle 6 Artikel werden entfernt, auch die offenen. $_irreversible',
      );
      expect(
        cleanupConfirmationAction(_german, preview),
        '6 Artikel entfernen',
      );
    });

    test('reads in English', () {
      final preview = _preview(CleanupScope.all, count: 6);

      expect(
        cleanupConfirmationMessage(_english, preview),
        "All 6 items will be removed, including open ones. This can't be "
        'undone.',
      );
    });
  });

  group('cleanupConfirmationIcon', () {
    test('uses the checklist for checked items and the sweep for the list', () {
      expect(
        cleanupConfirmationIcon(CleanupScope.checkedOnly),
        Symbols.checklist_rtl_rounded,
      );
      expect(
        cleanupConfirmationIcon(CleanupScope.all),
        Symbols.delete_sweep_rounded,
      );
    });
  });

  group('delete list confirmation texts', () {
    test('names the list in the title', () {
      expect(
        deleteListConfirmationTitle(_german, 'Wocheneinkauf'),
        'Wocheneinkauf löschen?',
      );
    });

    test('names an unnamed list Einkaufsliste', () {
      expect(
        deleteListConfirmationTitle(_german, ''),
        'Einkaufsliste löschen?',
      );
    });

    test('distinguishes none, one and many items', () {
      expect(
        deleteListConfirmationMessage(_german, 0),
        'Die leere Liste wird endgültig gelöscht.',
      );
      expect(
        deleteListConfirmationMessage(_german, 1),
        'Die Liste und ihr einziger Artikel werden endgültig gelöscht.',
      );
      expect(
        deleteListConfirmationMessage(_german, 7),
        'Die Liste und alle 7 Artikel werden endgültig gelöscht.',
      );
    });

    test('reads in English', () {
      expect(deleteListConfirmationTitle(_english, 'Weekly'), 'Delete Weekly?');
      expect(
        deleteListConfirmationMessage(_english, 7),
        'The list and all 7 items will be deleted for good.',
      );
    });
  });

  group('showCleanupConfirmation', () {
    final preview = _preview(
      CleanupScope.checkedOnly,
      count: 2,
      names: ['Milch', 'Brot'],
    );

    testWidgets('shows the confirmation in the destructive tone', (
      tester,
    ) async {
      final result = showCleanupConfirmation(await _pumpHost(tester), preview);
      await tester.pumpAndSettle();

      expect(find.text('2 abgehakte Artikel entfernen?'), findsOneWidget);
      expect(
        find.text('Milch und Brot werden entfernt. $_irreversible'),
        findsOneWidget,
      );
      expect(
        tester.widget<ConfirmationDialog>(find.byType(ConfirmationDialog)).tone,
        DialogTone.destructive,
      );

      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();
      expect(await result, isFalse);
    });

    testWidgets('confirming returns true', (tester) async {
      final result = showCleanupConfirmation(await _pumpHost(tester), preview);
      await tester.pumpAndSettle();

      await tester.tap(find.text('2 Artikel entfernen'));
      await tester.pumpAndSettle();

      expect(await result, isTrue);
    });

    testWidgets('tapping the barrier returns false', (tester) async {
      final result = showCleanupConfirmation(await _pumpHost(tester), preview);
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(await result, isFalse);
    });

    testWidgets('a long name wraps and the dialog scrolls instead of '
        'overflowing', (tester) async {
      final longPreview = _preview(
        CleanupScope.all,
        count: 1,
        names: ['Süßkartoffeln ' * 40],
      );
      unawaited(showCleanupConfirmation(await _pumpHost(tester), longPreview));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
    });
  });

  group('showDeleteListConfirmation', () {
    Future<bool> open(BuildContext context) => showDeleteListConfirmation(
      context,
      listName: 'Wocheneinkauf',
      itemCount: 7,
    );

    testWidgets('shows name and count with the delete action', (tester) async {
      unawaited(open(await _pumpHost(tester)));
      await tester.pumpAndSettle();

      expect(find.text('Wocheneinkauf löschen?'), findsOneWidget);
      expect(
        find.text('Die Liste und alle 7 Artikel werden endgültig gelöscht.'),
        findsOneWidget,
      );
      expect(find.text('Liste löschen'), findsOneWidget);
      expect(
        tester.widget<ConfirmationDialog>(find.byType(ConfirmationDialog)).tone,
        DialogTone.destructive,
      );
    });

    testWidgets('confirming returns true', (tester) async {
      final result = open(await _pumpHost(tester));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Liste löschen'));
      await tester.pumpAndSettle();

      expect(await result, isTrue);
    });

    testWidgets('cancelling returns false', (tester) async {
      final result = open(await _pumpHost(tester));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Abbrechen'));
      await tester.pumpAndSettle();

      expect(await result, isFalse);
    });

    testWidgets('tapping the barrier returns false', (tester) async {
      final result = open(await _pumpHost(tester));
      await tester.pumpAndSettle();

      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();

      expect(await result, isFalse);
    });
  });
}
