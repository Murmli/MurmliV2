import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/recipe_link.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_last_change.dart';
import 'package:app/app/features/shopping_list/models/sharing/members/shopping_list_member.dart';
import 'package:app/app/features/shopping_list/models/time/relative_day.dart';
import 'package:app/app/features/shopping_list/views/menus/shopping_item_menu_view.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/components/lists/record_markers.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

ShoppingItem _item({
  String name = 'Milch',
  double? quantity,
  String? unitKey,
  bool checked = false,
  bool aiPending = false,
  RecipeLink? recipeLink,
}) => ShoppingItem(
  id: 'item',
  listId: 'list',
  name: name,
  quantity: quantity,
  unitKey: unitKey,
  category: MarketCategory.dairy,
  checked: checked,
  aiPending: aiPending,
  language: 'de',
  createdAt: DateTime.utc(2026),
  changedAt: DateTime.utc(2026),
  changedBy: null,
  recipeLink: recipeLink,
);

ShoppingItemLastChange _lastChange({
  String name = 'Anna',
  bool isOwn = false,
  RelativeDay day = RelativeDay.today,
}) => ShoppingItemLastChange(
  person: ShoppingListMember(
    id: 'member',
    name: name,
    isOwner: false,
    isOwn: isOwn,
    isOwnershipOffered: false,
    colorIndex: isOwn ? null : 0,
  ),
  localTime: DateTime(2026, 2, 3, 14, 5),
  day: day,
);

class _Calls {
  int edited = 0;
  int categoryChanges = 0;
  int deleted = 0;
}

Future<_Calls> _pumpMenu(
  WidgetTester tester,
  ShoppingItem item, {
  ShoppingItemLastChange? lastChange,
  bool isWaitingToSync = false,
}) async {
  final calls = _Calls();
  await pumpView(
    tester,
    ShoppingItemMenuView(
      item: item,
      lastChange: lastChange,
      isWaitingToSync: isWaitingToSync,
      onEdit: () => calls.edited++,
      onChangeCategory: () => calls.categoryChanges++,
      onDelete: () => calls.deleted++,
    ),
  );
  return calls;
}

void main() {
  group('ShoppingItemMenuView header', () {
    testWidgets('shows name and quantity of an item with a quantity', (
      tester,
    ) async {
      await _pumpMenu(tester, _item(quantity: 1.5, unitKey: 'liter'));

      expect(find.text('Milch · 1,5 l'), findsOneWidget);
    });

    testWidgets('shows only the name of an item without a quantity', (
      tester,
    ) async {
      await _pumpMenu(tester, _item());

      expect(find.text('Milch'), findsOneWidget);
      expect(find.textContaining('·'), findsNothing);
    });

    testWidgets('gives the screen reader the complete stored name', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final name = 'a' * 256;
      await _pumpMenu(tester, _item(name: name));

      expect(
        tester.getSemantics(find.text(name)),
        isSemantics(label: name, isHeader: true),
      );
      handle.dispose();
    });
  });

  group('ShoppingItemMenuView last change', () {
    setUpAll(() async {
      await AppLocale.en.build();
      await initializeDateFormatting('de');
      await initializeDateFormatting('en');
    });

    tearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));

    for (final (locale, lastChange, text) in [
      (
        AppLocale.de,
        _lastChange(),
        'Zuletzt geändert von Anna, heute um 14:05 Uhr',
      ),
      (
        AppLocale.de,
        _lastChange(isOwn: true, day: RelativeDay.yesterday),
        'Zuletzt geändert von dir, gestern um 14:05 Uhr',
      ),
      (
        AppLocale.de,
        _lastChange(name: ' ', day: RelativeDay.other),
        'Zuletzt geändert von jemandem ohne Namen, am 03.02.2026 um 14:05 Uhr',
      ),
      (
        AppLocale.en,
        _lastChange(day: RelativeDay.other),
        'Last changed by Anna, on Feb 3, 2026 at 2:05 PM',
      ),
    ]) {
      testWidgets('shows "$text"', (tester) async {
        LocaleSettings.setLocaleSync(locale);
        await _pumpMenu(tester, _item(), lastChange: lastChange);

        expect(find.text(text), findsOneWidget);
      });
    }

    testWidgets('shows nothing without a last change', (tester) async {
      await _pumpMenu(tester, _item());

      expect(find.textContaining('Zuletzt geändert'), findsNothing);
    });

    for (final textScale in [1.0, 2.0, 3.1]) {
      testWidgets('with a long name keeps every entry reachable on a small '
          'screen at text scale $textScale', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        tester.view
          ..physicalSize = const Size(320, 568)
          ..devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await _pumpMenu(
          tester,
          _item(name: 'Haferflocken kernig ' * 6, aiPending: true),
          lastChange: _lastChange(name: 'Annemarie ' * 4),
          isWaitingToSync: true,
        );

        expect(tester.takeException(), isNull);
        for (final entry in ['Bearbeiten', 'Kategorie ändern', 'Löschen']) {
          await tester.ensureVisible(find.text(entry));
          await tester.pumpAndSettle();
          expect(find.text(entry).hitTestable(), findsOneWidget);
        }
      });
    }
  });

  group('ShoppingItemMenuView markers', () {
    setUpAll(() async {
      await AppLocale.en.build();
    });

    tearDown(() => LocaleSettings.setLocaleSync(AppLocale.de));

    Finder symbolOf(RecordMarker marker) => find.byIcon(marker.symbol);

    for (final (locale, onlyOnDevice, awaitingAi) in [
      (
        AppLocale.de,
        'Nur auf diesem Gerät',
        'Noch nicht von der KI bearbeitet',
      ),
      (AppLocale.en, 'Only on this device', 'Not yet processed by the AI'),
    ]) {
      testWidgets('both explain themselves above the entries in '
          '${locale.languageCode}', (tester) async {
        LocaleSettings.setLocaleSync(locale);
        await _pumpMenu(tester, _item(aiPending: true), isWaitingToSync: true);

        final device = tester.getCenter(find.text(onlyOnDevice)).dy;
        final ai = tester.getCenter(find.text(awaitingAi)).dy;
        expect(symbolOf(RecordMarker.onlyOnDevice), findsOneWidget);
        expect(symbolOf(RecordMarker.awaitingAi), findsOneWidget);
        expect(device, lessThan(ai));
        expect(ai, lessThan(tester.getCenter(find.byType(ListEntry).first).dy));
      });
    }

    for (final (locale, checked, hint) in [
      (
        AppLocale.de,
        false,
        'Murmli ordnet den Eintrag ein, sobald die KI fertig ist.',
      ),
      (
        AppLocale.de,
        true,
        'Murmli ordnet den Eintrag ein, wenn du ihn wieder öffnest.',
      ),
      (AppLocale.en, true, 'Murmli will sort the entry in when you reopen it.'),
    ]) {
      testWidgets('a raw item, checked: $checked, says "$hint"', (
        tester,
      ) async {
        LocaleSettings.setLocaleSync(locale);
        await _pumpMenu(tester, _item(aiPending: true, checked: checked));

        expect(find.text(hint), findsOneWidget);
      });
    }

    testWidgets('an item without markers has no line for them', (tester) async {
      await _pumpMenu(tester, _item());

      for (final marker in RecordMarker.values) {
        expect(symbolOf(marker), findsNothing);
      }
    });

    testWidgets('only the marker of the item is explained', (tester) async {
      await _pumpMenu(tester, _item(), isWaitingToSync: true);

      expect(symbolOf(RecordMarker.onlyOnDevice), findsOneWidget);
      expect(symbolOf(RecordMarker.awaitingAi), findsNothing);
    });
  });

  group('ShoppingItemMenuView entries', () {
    testWidgets('offers the recipe entry only for a recipe item', (
      tester,
    ) async {
      await _pumpMenu(tester, _item());
      expect(find.text('Rezept anzeigen'), findsNothing);

      await _pumpMenu(
        tester,
        _item(
          recipeLink: const RecipeLink(
            recipeId: 'recipe',
            recipeName: 'Pfannkuchen',
          ),
        ),
      );

      expect(find.text('Rezept anzeigen'), findsOneWidget);
      expect(find.text('Pfannkuchen'), findsOneWidget);
    });

    testWidgets('the placeholder is announced as coming soon and a tap '
        'triggers no callback', (tester) async {
      final handle = tester.ensureSemantics();
      final calls = await _pumpMenu(tester, _item());

      expect(
        tester.getSemantics(find.text('Alternative finden')),
        isSemantics(label: 'Alternative finden', value: 'bald verfügbar'),
      );
      await tester.tap(find.text('Alternative finden'));
      await tester.pump();

      expect((calls.edited, calls.categoryChanges, calls.deleted), (0, 0, 0));
      handle.dispose();
    });

    testWidgets('edit calls only its own callback once', (tester) async {
      final calls = await _pumpMenu(tester, _item());

      await tester.tap(find.text('Bearbeiten'));

      expect((calls.edited, calls.categoryChanges, calls.deleted), (1, 0, 0));
    });

    testWidgets('change category follows edit and calls only its own callback '
        'once', (tester) async {
      final calls = await _pumpMenu(tester, _item());

      expect(
        tester.getTopLeft(find.text('Kategorie ändern')).dy,
        greaterThan(tester.getTopLeft(find.text('Bearbeiten')).dy),
      );
      await tester.tap(find.text('Kategorie ändern'));

      expect((calls.edited, calls.categoryChanges, calls.deleted), (0, 1, 0));
    });

    testWidgets('delete is neutral because deleting offers undo', (
      tester,
    ) async {
      await _pumpMenu(tester, _item());

      expect(
        tester
            .widget<ListEntry>(find.widgetWithText(ListEntry, 'Löschen'))
            .isDestructive,
        isFalse,
      );
    });

    for (final checked in [false, true]) {
      testWidgets('delete calls only its own callback once for '
          '${checked ? 'a checked' : 'an open'} item', (tester) async {
        final calls = await _pumpMenu(tester, _item(checked: checked));

        await tester.tap(find.text('Löschen'));

        expect((calls.edited, calls.categoryChanges, calls.deleted), (0, 0, 1));
      });
    }
  });
}
