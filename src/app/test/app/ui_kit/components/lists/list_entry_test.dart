import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

void main() {
  group('ListEntry', () {
    testWidgets('tapping an entry calls onTap and announces its title', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      var tapCount = 0;
      await pumpComponent(
        tester,
        ListEntry(
          icon: Icons.description_outlined,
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
      semanticsHandle.dispose();
    });

    testWidgets('an entry without onTap is no button and stays enabled', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        const ListEntry(icon: Icons.info_outline, title: 'Version'),
      );

      expect(
        tester.getSemantics(find.byType(ListEntry)),
        isSemantics(isButton: false, hasEnabledState: true, isEnabled: true),
      );
      semanticsHandle.dispose();
    });

    testWidgets('a disabled entry ignores taps and is announced as disabled', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      var tapCount = 0;
      await pumpComponent(
        tester,
        ListEntry(
          icon: Icons.logout,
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
      semanticsHandle.dispose();
    });

    testWidgets('a selected entry is announced as selected', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        ListEntry(
          icon: Icons.translate,
          title: 'Deutsch',
          isSelected: true,
          onTap: () {},
        ),
      );

      expect(
        tester.getSemantics(find.byType(ListEntry)),
        isSemantics(hasSelectedState: true, isSelected: true),
      );
      semanticsHandle.dispose();
    });

    testWidgets('an entry announces whether it is expanded', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      Widget entry({required bool isExpanded}) => ListEntry(
        icon: Icons.expand_more,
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
      semanticsHandle.dispose();
    });

    testWidgets('an entry announces its semantics value', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        ListEntry(
          icon: Icons.description_outlined,
          title: 'Lizenzen',
          semanticsValue: '3',
          onTap: () {},
        ),
      );

      expect(
        tester.getSemantics(find.byType(ListEntry)),
        isSemantics(value: '3'),
      );
      semanticsHandle.dispose();
    });
  });
}
