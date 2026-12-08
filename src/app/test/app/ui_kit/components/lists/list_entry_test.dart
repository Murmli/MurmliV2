import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/components/lists/list_entry.dart';
import 'package:app/app/ui_kit/components/round_icon_button.dart';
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

    test('an entry needs exactly one of icon and leading', () {
      expect(() => ListEntry(title: 'Liste'), throwsAssertionError);
      expect(
        () => ListEntry(
          icon: Icons.list,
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
      expect(find.byIcon(Icons.check), findsOneWidget);
    });

    testWidgets('a selected entry shows the check before its trailing widget', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        ListEntry(
          icon: Icons.list,
          title: 'Wocheneinkauf',
          isSelected: true,
          trailing: const Icon(Icons.edit, key: Key('pencil')),
          onTap: () {},
        ),
      );

      expect(find.byIcon(Icons.check), findsOneWidget);
      expect(find.byKey(const Key('pencil')), findsOneWidget);
      expect(
        tester.getTopLeft(find.byIcon(Icons.check)).dx,
        lessThan(tester.getTopLeft(find.byKey(const Key('pencil'))).dx),
      );
    });

    testWidgets('a selected entry without trailing shows only the check', (
      tester,
    ) async {
      await pumpComponent(
        tester,
        ListEntry(
          icon: Icons.list,
          title: 'Wocheneinkauf',
          isSelected: true,
          onTap: () {},
        ),
      );

      expect(find.byIcon(Icons.check), findsOneWidget);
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
          icon: Icons.list,
          title: 'Wocheneinkauf',
          isSelected: true,
          trailing: RoundIconButton(
            icon: Icons.edit,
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
