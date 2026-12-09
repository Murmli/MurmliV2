import 'package:app/app/features/shopping_list/views/menus/shopping_debug_menu_section.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../helpers/pump/pump_view.dart';

Finder _tile(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(ListTile));

void main() {
  group('ShoppingDebugMenuSection', () {
    testWidgets('shows the development label with both entries enabled', (
      tester,
    ) async {
      await pumpView(
        tester,
        ShoppingDebugMenuSection(onAddSampleItems: () {}, onFillList: () {}),
      );

      expect(find.text('ENTWICKLUNG'), findsOneWidget);
      expect(
        tester.widget<ListTile>(_tile('Beispielartikel hinzufügen')).enabled,
        isTrue,
      );
      expect(
        tester
            .widget<ListTile>(_tile('Liste auf 1.000 Artikel auffüllen'))
            .enabled,
        isTrue,
      );
    });

    testWidgets('calls only the tapped entry once', (tester) async {
      final calls = <String>[];
      await pumpView(
        tester,
        ShoppingDebugMenuSection(
          onAddSampleItems: () => calls.add('addSampleItems'),
          onFillList: () => calls.add('fillList'),
        ),
      );

      await tester.tap(find.text('Liste auf 1.000 Artikel auffüllen'));
      await tester.tap(find.text('Beispielartikel hinzufügen'));

      expect(calls, ['fillList', 'addSampleItems']);
    });

    testWidgets('draws both entries disabled without callbacks', (
      tester,
    ) async {
      await pumpView(tester, const ShoppingDebugMenuSection());

      expect(
        tester.widget<ListTile>(_tile('Beispielartikel hinzufügen')).enabled,
        isFalse,
      );
      expect(
        tester
            .widget<ListTile>(_tile('Liste auf 1.000 Artikel auffüllen'))
            .enabled,
        isFalse,
      );
    });
  });
}
