import 'package:app/app/ui_kit/components/lists/card_group.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

const _tallerThanMinimumTileHeight = 100.0;
const _firstContentKey = Key('first-content');
const _secondContentKey = Key('second-content');

ListTile _entry(Key contentKey) => ListTile(
  title: SizedBox(key: contentKey, height: _tallerThanMinimumTileHeight),
);

Future<void> _pumpInScrollView(WidgetTester tester, Widget child) =>
    pumpComponent(tester, SingleChildScrollView(child: child));

({double top, double bottom}) _distancesToEdges(
  WidgetTester tester,
  Type outerType,
) {
  final outer = tester.getRect(find.byType(outerType));
  final content = tester.getRect(find.byKey(_firstContentKey));
  return (top: content.top - outer.top, bottom: outer.bottom - content.bottom);
}

void main() {
  group('CardGroup', () {
    testWidgets(
      'the content of several entries keeps 12 to the edges of the card and to the divider',
      (tester) async {
        await _pumpInScrollView(
          tester,
          CardGroup(
            children: [_entry(_firstContentKey), _entry(_secondContentKey)],
          ),
        );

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
      'the content of a single entry keeps 8 more to the edges of the card than the entry keeps on its own',
      (tester) async {
        await _pumpInScrollView(tester, _entry(_firstContentKey));
        final alone = _distancesToEdges(tester, ListTile);

        await _pumpInScrollView(
          tester,
          CardGroup(children: [_entry(_firstContentKey)]),
        );

        final inCard = _distancesToEdges(tester, CardGroup);
        expect(inCard.top - alone.top, 8);
        expect(inCard.bottom - alone.bottom, 8);
      },
    );
  });
}
