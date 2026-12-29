import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

Color? paintedColor(WidgetTester tester, String text) => tester
    .widget<RichText>(
      find.descendant(of: find.text(text), matching: find.byType(RichText)),
    )
    .text
    .style
    ?.color;

Future<void> withSemantics(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  final semanticsHandle = tester.ensureSemantics();
  try {
    await body();
  } finally {
    semanticsHandle.dispose();
  }
}

void main() {
  group('ListEntry', () {
    testWidgets('tapping an entry calls onTap and announces its title', (
      tester,
    ) async {
      await withSemantics(tester, () async {
        var tapCount = 0;
        await pumpComponent(
          tester,
          ListEntry(
            icon: Symbols.description_rounded,
            title: 'Lizenzen',
            onTap: () => tapCount++,
          ),
        );

        await tester.tap(find.byType(ListEntry));
        await tester.pump();

        expect(tapCount, 1);
        expect(
          tester.getSemantics(find.byType(ListEntry)),
          isSemantics(label: 'Lizenzen'),
        );
      });
    });

    testWidgets('an entry without onTap is no button and stays enabled', (
      tester,
    ) async {
      await withSemantics(tester, () async {
        await pumpComponent(
          tester,
          const ListEntry(icon: Symbols.info_rounded, title: 'Version'),
        );

        expect(
          tester.getSemantics(find.byType(ListEntry)),
          isSemantics(isButton: false, hasEnabledState: true, isEnabled: true),
        );
      });
    });

    testWidgets('a disabled entry ignores taps and is announced as disabled', (
      tester,
    ) async {
      await withSemantics(tester, () async {
        var tapCount = 0;
        await pumpComponent(
          tester,
          ListEntry(
            icon: Symbols.logout_rounded,
            title: 'Abmelden',
            isEnabled: false,
            onTap: () => tapCount++,
          ),
        );

        await tester.tap(find.byType(ListEntry), warnIfMissed: false);
        await tester.pump();

        expect(tapCount, 0);
        expect(
          tester.getSemantics(find.byType(ListEntry)),
          isSemantics(isButton: true, hasEnabledState: true, isEnabled: false),
        );
      });
    });

    testWidgets('a selected entry is announced as selected', (tester) async {
      await withSemantics(tester, () async {
        await pumpComponent(
          tester,
          ListEntry(
            icon: Symbols.translate_rounded,
            title: 'Deutsch',
            isSelected: true,
            onTap: () {},
          ),
        );

        expect(
          tester.getSemantics(find.byType(ListEntry)),
          isSemantics(hasSelectedState: true, isSelected: true),
        );
      });
    });

    test('an entry needs exactly one of icon and leading', () {
      expect(() => ListEntry(title: 'Liste'), throwsAssertionError);
      expect(
        () => ListEntry(
          icon: Symbols.list_rounded,
          leading: const SizedBox(),
          title: 'Liste',
        ),
        throwsAssertionError,
      );
    });

    testWidgets('a leading widget replaces the icon tile and keeps the check', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        ListEntry(
          leading: const SizedBox(key: Key('leading')),
          title: 'Obst',
          isSelected: true,
          onTap: () {},
        ),
      );

      expect(find.byKey(const Key('leading')), findsOneWidget);
      expect(find.byType(IconTile), findsNothing);
      expect(find.byIcon(Symbols.check_rounded), findsOneWidget);
    });

    testWidgets('a selected entry shows the check before its trailing widget', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        ListEntry(
          icon: Symbols.list_rounded,
          title: 'Wocheneinkauf',
          isSelected: true,
          trailing: const Icon(Symbols.edit_rounded, key: Key('pencil')),
          onTap: () {},
        ),
      );

      expect(find.byIcon(Symbols.check_rounded), findsOneWidget);
      expect(find.byKey(const Key('pencil')), findsOneWidget);
      expect(
        tester.getTopLeft(find.byIcon(Symbols.check_rounded)).dx,
        lessThan(tester.getTopLeft(find.byKey(const Key('pencil'))).dx),
      );
    });

    testWidgets('a selected entry without trailing shows only the check', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        ListEntry(
          icon: Symbols.list_rounded,
          title: 'Wocheneinkauf',
          isSelected: true,
          onTap: () {},
        ),
      );

      expect(find.byIcon(Symbols.check_rounded), findsOneWidget);
      expect(find.byType(Row), findsNothing);
    });

    testWidgets('tapping the trailing button does not tap the entry', (
      tester,
    ) async {
      var entryTapCount = 0;
      var buttonTapCount = 0;
      await pumpComponent(
        tester,
        ListEntry(
          icon: Symbols.list_rounded,
          title: 'Wocheneinkauf',
          isSelected: true,
          trailing: RoundIconButton(
            icon: Symbols.edit_rounded,
            tooltip: 'Umbenennen',
            variant: RoundIconButtonVariant.plain,
            onPressed: () => buttonTapCount++,
          ),
          onTap: () => entryTapCount++,
        ),
      );

      await tester.tap(find.byType(RoundIconButton));
      await tester.pump();

      expect(buttonTapCount, 1);
      expect(entryTapCount, 0);
    });

    testWidgets('an entry announces whether it is expanded', (tester) async {
      await withSemantics(tester, () async {
        Widget entry({required bool isExpanded}) => ListEntry(
          icon: Symbols.expand_more_rounded,
          title: 'Erledigt',
          isExpanded: isExpanded,
          onTap: () {},
        );

        await pumpComponent(tester, entry(isExpanded: false));
        expect(
          tester.getSemantics(find.byType(ListEntry)),
          isSemantics(hasExpandedState: true, isExpanded: false),
        );

        await pumpComponent(tester, entry(isExpanded: true));
        expect(
          tester.getSemantics(find.byType(ListEntry)),
          isSemantics(hasExpandedState: true, isExpanded: true),
        );
      });
    });

    testWidgets('an entry announces its semantics value', (tester) async {
      await withSemantics(tester, () async {
        await pumpComponent(
          tester,
          ListEntry(
            icon: Symbols.description_rounded,
            title: 'Lizenzen',
            semanticsValue: '3',
            onTap: () {},
          ),
        );

        expect(
          tester.getSemantics(find.byType(ListEntry)),
          isSemantics(value: '3'),
        );
      });
    });

    testWidgets(
      'a menu entry keeps the surrounding list tile theme and applies the menu measures',
      (tester) async {
        const surroundingTileColor = Color(0xFF123456);
        await pumpComponent(
          tester,
          ListTileTheme(
            data: const ListTileThemeData(tileColor: surroundingTileColor),
            child: ListEntry(
              icon: Symbols.settings_rounded,
              title: 'Einstellungen',
              variant: ListEntryVariant.menu,
              onTap: () {},
            ),
          ),
        );

        final theme = ListTileTheme.of(tester.element(find.byType(ListTile)));

        expect(theme.tileColor, surroundingTileColor);
        expect(theme.minTileHeight, 56);
        expect(theme.horizontalTitleGap, 14);
      },
    );

    for (final variant in [
      ListEntryVariant.menu,
      ListEntryVariant.menuWithFullSubtitle,
    ]) {
      testWidgets('an entry of the variant ${variant.name} starts with its '
          'leading widget and ends with its trailing widget', (tester) async {
        await pumpComponent(
          tester,
          Center(
            child: SizedBox(
              width: 300,
              child: ListEntry(
                variant: variant,
                leading: const SizedBox.square(
                  key: Key('leading'),
                  dimension: 40,
                ),
                title: 'Mitglieder',
                trailing: const SizedBox.square(
                  key: Key('trailing'),
                  dimension: 24,
                ),
              ),
            ),
          ),
        );

        final entry = tester.getRect(find.byType(ListEntry));

        expect(
          (
            tester.getRect(find.byKey(const Key('leading'))).left,
            tester.getRect(find.byKey(const Key('trailing'))).right,
          ),
          (entry.left, entry.right),
        );
      });
    }

    testWidgets('a destructive entry paints its title in categoryRed', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        ListEntry(
          icon: Symbols.delete_rounded,
          title: 'Konto löschen',
          isDestructive: true,
          onTap: () {},
        ),
      );

      expect(
        paintedColor(tester, 'Konto löschen'),
        tester.element(find.byType(ListEntry)).colors.categoryRed,
      );
    });

    testWidgets('a disabled entry keeps its subtitle in inkSecondary', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        ListEntry(
          icon: Symbols.logout_rounded,
          title: 'Abmelden',
          subtitle: 'Nicht verfügbar',
          isEnabled: false,
          onTap: () {},
        ),
      );

      final colors = tester.element(find.byType(ListEntry)).colors;
      expect(paintedColor(tester, 'Abmelden'), colors.inkTertiary);
      expect(paintedColor(tester, 'Nicht verfügbar'), colors.inkSecondary);
    });
  });
}
