import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/components/lists/card_group.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/components/lists/switch_entry.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

const _tallerThanMinimumTileHeight = 100.0;
const _firstContentKey = Key('first-content');
const _secondContentKey = Key('second-content');
final _wrappingText = 'Subtitle ' * 30;

ListTile _entry(Key contentKey) => ListTile(
  title: SizedBox(key: contentKey, height: _tallerThanMinimumTileHeight),
);

Future<void> _pumpCardGroup(WidgetTester tester, List<Widget> children) =>
    pumpComponent(
      tester,
      SingleChildScrollView(child: CardGroup(children: children)),
    );

void main() {
  group('CardGroup', () {
    testWidgets(
      'the content of several entries keeps 12 to the edges of the card and to the divider',
      (tester) async {
        await _pumpCardGroup(tester, [
          _entry(_firstContentKey),
          _entry(_secondContentKey),
        ]);

        final card = tester.getRect(find.byType(CardGroup));
        final divider = tester.getRect(find.byType(Divider));
        final firstContent = tester.getRect(find.byKey(_firstContentKey));
        final secondContent = tester.getRect(find.byKey(_secondContentKey));
        expect(firstContent.top - card.top, 12);
        expect(divider.top - firstContent.bottom, 12);
        expect(secondContent.top - divider.bottom, 12);
        expect(card.bottom - secondContent.bottom, 12);
      },
    );

    testWidgets(
      'the content of a single entry keeps 12 to both edges of the card',
      (tester) async {
        await _pumpCardGroup(tester, [_entry(_firstContentKey)]);

        final card = tester.getRect(find.byType(CardGroup));
        final content = tester.getRect(find.byKey(_firstContentKey));
        expect(content.top - card.top, 12);
        expect(card.bottom - content.bottom, 12);
      },
    );

    for (final (description, entry, end) in [
      (
        'a switch',
        SwitchEntry(
          icon: Symbols.vibration_rounded,
          title: 'Title',
          subtitle: _wrappingText,
          value: true,
          onChanged: (_) {},
        ),
        find.byType(Switch),
      ),
      (
        'a small trailing icon',
        ListEntry(
          icon: Symbols.mail_rounded,
          title: 'Title',
          subtitle: _wrappingText,
          trailing: const Icon(Symbols.chevron_right_rounded),
        ),
        find.byIcon(Symbols.chevron_right_rounded),
      ),
    ]) {
      testWidgets(
        'an entry with wrapped text keeps its icon tile 12 below the top of the card and $description centered on the tile',
        (tester) async {
          await _pumpCardGroup(tester, [entry]);

          final card = tester.getRect(find.byType(CardGroup));
          final iconTile = tester.getRect(find.byType(IconTile));
          expect(
            tester.getSize(find.text(_wrappingText)).height,
            greaterThan(iconTile.height),
          );
          expect(iconTile.top - card.top, 12);
          expect(tester.getCenter(end).dy, iconTile.center.dy);
        },
      );
    }

    for (final (description, entry) in [
      (
        'a list entry',
        const ListEntry(
          icon: Symbols.mail_rounded,
          title: 'Title',
          subtitle: 'Subtitle',
        ),
      ),
      (
        'a switch entry',
        SwitchEntry(
          icon: Symbols.vibration_rounded,
          title: 'Title',
          subtitle: 'Subtitle',
          value: true,
          onChanged: (_) {},
        ),
      ),
    ]) {
      testWidgets(
        'the icon tile of $description with a subtitle keeps 12 to both edges of the card with small system text',
        (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = 0.85;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await _pumpCardGroup(tester, [entry]);

          final card = tester.getRect(find.byType(CardGroup));
          final iconTile = tester.getRect(find.byType(IconTile));
          expect(iconTile.top - card.top, 12);
          expect(card.bottom - iconTile.bottom, 12);
        },
      );
    }
  });
}
