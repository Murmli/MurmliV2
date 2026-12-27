import 'dart:async';

import 'package:app/app/features/shopping_list/models/screen/cleanup_preview.dart';
import 'package:app/app/features/shopping_list/views/menus/cleanup_confirmation.dart';
import 'package:app/app/ui_kit/components/dialogs/confirmation_dialog.dart';
import 'package:app/app/ui_kit/components/dialogs/dialog_frame.dart';
import 'package:app/app/ui_kit/foundations/app_theme.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _german = AppLocale.de.buildSync();
late final Translations _english;

CleanupPreview _preview({required int count, List<String> names = const []}) =>
    CleanupPreview(
      listId: 'list',
      itemIds: [for (var index = 0; index < count; index++) 'item$index'],
      names: names,
    );

const _irreversible = 'Das lässt sich nicht rückgängig machen.';

String _deleteListTitle(Translations translations, String listName) =>
    deleteListConfirmationContent(
      translations,
      listName: listName,
      itemCount: 0,
      isShared: false,
    ).title;

String _deleteListMessage(
  Translations translations,
  int itemCount, {
  bool isShared = false,
}) => deleteListConfirmationContent(
  translations,
  listName: '',
  itemCount: itemCount,
  isShared: isShared,
).message;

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

  group('cleanup confirmation texts for clearing the list', () {
    test('says that open items go too for several names', () {
      final preview = _preview(count: 2, names: ['Milch', 'Brot']);

      expect(
        cleanupConfirmationContent(_german, preview).message,
        'Milch und Brot werden entfernt, auch die offenen. $_irreversible',
      );
    });

    test('keeps the display order of three names', () {
      final preview = _preview(count: 3, names: ['Milch', 'Brot', 'Eier']);

      expect(
        cleanupConfirmationContent(_german, preview).message,
        'Milch, Brot und Eier werden entfernt, auch die offenen. '
        '$_irreversible',
      );
    });

    test('names one item in the singular', () {
      final preview = _preview(count: 1, names: ['Milch']);

      expect(
        cleanupConfirmationContent(_german, preview).message,
        'Milch wird entfernt. $_irreversible',
      );
    });

    test('states the count from four items on', () {
      final preview = _preview(count: 6);

      expect(
        cleanupConfirmationContent(_german, preview).message,
        'Alle 6 Artikel werden entfernt, auch die offenen. $_irreversible',
      );
    });

    test('reads in English', () {
      final preview = _preview(count: 6);

      expect(
        cleanupConfirmationContent(_english, preview).message,
        "All 6 items will be removed, including open ones. This can't be "
        'undone.',
      );
    });
  });

  group('delete list confirmation texts', () {
    test('names the list in the title', () {
      expect(
        _deleteListTitle(_german, 'Wocheneinkauf'),
        'Wocheneinkauf löschen?',
      );
    });

    test('names an unnamed list Einkaufsliste', () {
      expect(_deleteListTitle(_german, ''), 'Einkaufsliste löschen?');
    });

    test('distinguishes none, one and many items', () {
      expect(
        _deleteListMessage(_german, 0),
        'Die leere Liste wird endgültig gelöscht.',
      );
      expect(
        _deleteListMessage(_german, 1),
        'Die Liste und ihr einziger Artikel werden endgültig gelöscht.',
      );
      expect(
        _deleteListMessage(_german, 7),
        'Die Liste und alle 7 Artikel werden endgültig gelöscht.',
      );
    });

    test('says for a shared list that every member loses it', () {
      expect(
        [
          for (final itemCount in [0, 1, 7])
            _deleteListMessage(_german, itemCount, isShared: true),
        ],
        [
          'Die leere Liste wird für alle Mitglieder endgültig gelöscht.',
          'Die Liste und ihr einziger Artikel werden für alle Mitglieder '
              'endgültig gelöscht.',
          'Die Liste und alle 7 Artikel werden für alle Mitglieder endgültig '
              'gelöscht.',
        ],
      );
      expect(
        _deleteListMessage(_english, 7, isShared: true),
        'The list and all 7 items will be deleted for good for all members.',
      );
    });

    test('reads in English', () {
      expect(_deleteListTitle(_english, 'Weekly'), 'Delete Weekly?');
      expect(
        _deleteListMessage(_english, 7),
        'The list and all 7 items will be deleted for good.',
      );
    });
  });

  group('showCleanupConfirmation', () {
    final preview = _preview(count: 2, names: ['Milch', 'Brot']);

    testWidgets('shows the confirmation in the destructive tone', (
      tester,
    ) async {
      final result = showCleanupConfirmation(await _pumpHost(tester), preview);
      await tester.pumpAndSettle();

      expect(find.text('Liste leeren?'), findsOneWidget);
      expect(
        find.text(
          'Milch und Brot werden entfernt, auch die offenen. $_irreversible',
        ),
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
      final longPreview = _preview(count: 1, names: ['Süßkartoffeln ' * 40]);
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
      isShared: false,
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
