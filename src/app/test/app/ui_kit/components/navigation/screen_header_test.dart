import 'package:app/app/ui_kit/components/navigation/screen_header.dart';
import 'package:app/app/ui_kit/foundations/app_haptics.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/haptics.dart';
import '../../../../helpers/pump/pump_component.dart';

Future<void> _pumpRenamableHeader(
  WidgetTester tester, {
  VoidCallback? onTitleTap,
  VoidCallback? onTitleLongPress,
}) => pumpComponent(
  tester,
  ScreenHeader(
    title: 'Einkaufsliste',
    onTitleTap: onTitleTap ?? () {},
    titleTapHint: 'Liste wechseln',
    onTitleLongPress: onTitleLongPress ?? () {},
    titleLongPressLabel: 'Umbenennen',
  ),
);

void main() {
  group('ScreenHeader', () {
    testWidgets('tapping a tappable title calls onTitleTap once', (
      tester,
    ) async {
      var tapCount = 0;
      await pumpComponent(
        tester,
        ScreenHeader(
          title: 'Einkaufsliste',
          onTitleTap: () => tapCount++,
          titleTapHint: 'Liste wechseln',
        ),
      );

      await tester.tap(find.text('Einkaufsliste'));
      await tester.pump();

      expect(tapCount, 1);
    });

    testWidgets('a header without onTitleTap shows no chevron and no button '
        'and is announced as a header', (tester) async {
      final semanticsHandle = tester.ensureSemantics();
      await pumpComponent(tester, const ScreenHeader(title: 'Rezepte'));

      expect(find.byIcon(Symbols.keyboard_arrow_down_rounded), findsNothing);
      expect(
        tester.getSemantics(find.text('Rezepte')),
        isSemantics(label: 'Rezepte', isButton: false, isHeader: true),
      );
      semanticsHandle.dispose();
    });

    testWidgets('a tappable title starts at the same edge as a title that is '
        'not tappable', (tester) async {
      final title = find.text('Einkaufsliste');
      await pumpComponent(tester, const ScreenHeader(title: 'Einkaufsliste'));
      final startOfPlainTitle = tester.getTopLeft(title).dx;

      await _pumpRenamableHeader(tester);

      expect(tester.getTopLeft(title).dx, startOfPlainTitle);
    });

    testWidgets('a tappable title is announced as one button with its hint', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        ScreenHeader(
          title: 'Einkaufsliste',
          onTitleTap: () {},
          titleTapHint: 'Liste wechseln',
        ),
      );

      expect(find.byIcon(Symbols.keyboard_arrow_down_rounded), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('Einkaufsliste')),
        isSemantics(
          label: 'Einkaufsliste',
          hint: 'Liste wechseln',
          isButton: true,
        ),
      );
      semanticsHandle.dispose();
    });

    testWidgets(
      'long pressing the title calls onTitleLongPress, not onTitleTap',
      (tester) async {
        var tapCount = 0;
        var longPressCount = 0;
        await _pumpRenamableHeader(
          tester,
          onTitleTap: () => tapCount++,
          onTitleLongPress: () => longPressCount++,
        );

        await tester.longPress(find.text('Einkaufsliste'));
        await tester.pump();

        expect((tapCount, longPressCount), (0, 1));
      },
    );

    testWidgets('screen readers reach the long press as a named action', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      var longPressCount = 0;
      await _pumpRenamableHeader(
        tester,
        onTitleLongPress: () => longPressCount++,
      );

      expect(
        tester.getSemantics(find.bySemanticsLabel('Einkaufsliste')),
        isSemantics(
          label: 'Einkaufsliste',
          isButton: true,
          customActions: [const CustomSemanticsAction(label: 'Umbenennen')],
        ),
      );
      tester.semantics.customAction(
        find.semantics.byLabel('Einkaufsliste'),
        const CustomSemanticsAction(label: 'Umbenennen'),
      );
      expect(longPressCount, 1);
      semanticsHandle.dispose();
    });

    testWidgets('long pressing the title plays the threshold haptic instead '
        'of the system vibration', (tester) async {
      final haptics = recordHaptics(tester);
      var longPressCount = 0;
      await _pumpRenamableHeader(
        tester,
        onTitleLongPress: () => longPressCount++,
      );

      await tester.longPress(find.text('Einkaufsliste'));
      await tester.pump();

      expect(longPressCount, 1);
      expect(haptics, ['HapticFeedbackType.mediumImpact']);
    });

    testWidgets('long pressing the title with haptics switched off calls '
        'onTitleLongPress without any vibration', (tester) async {
      AppHaptics.enabled = false;
      addTearDown(() => AppHaptics.enabled = true);
      final haptics = recordHaptics(tester);
      var longPressCount = 0;
      await _pumpRenamableHeader(
        tester,
        onTitleLongPress: () => longPressCount++,
      );

      await tester.longPress(find.text('Einkaufsliste'));
      await tester.pump();

      expect(longPressCount, 1);
      expect(haptics, isEmpty);
    });

    testWidgets('tapping a renamable title calls onTitleTap without any '
        'vibration', (tester) async {
      final haptics = recordHaptics(tester);
      var tapCount = 0;
      await _pumpRenamableHeader(tester, onTitleTap: () => tapCount++);

      await tester.tap(find.text('Einkaufsliste'));
      await tester.pump();

      expect(tapCount, 1);
      expect(haptics, isEmpty);
    });

    testWidgets('a long title leaves room for its accessory and keeps more '
        'than half of the width', (tester) async {
      const accessoryKey = Key('accessory');
      await pumpComponent(
        tester,
        ScreenHeader(
          title: 'Einkaufsliste ' * 10,
          onTitleTap: () {},
          titleTapHint: 'Liste wechseln',
          titleAccessory: const SizedBox(
            key: accessoryKey,
            width: double.infinity,
            height: 20,
          ),
        ),
      );

      final accessory = tester.getRect(find.byKey(accessoryKey));
      final title = tester.getRect(find.textContaining('Einkaufsliste'));
      expect(tester.takeException(), isNull);
      expect(accessory.left, greaterThan(title.right));
      expect(title.width, greaterThan(accessory.width));
    });

    testWidgets('tapping the accessory does not tap the title', (tester) async {
      var titleTapCount = 0;
      var accessoryTapCount = 0;
      await pumpComponent(
        tester,
        ScreenHeader(
          title: 'Einkaufsliste',
          onTitleTap: () => titleTapCount++,
          titleTapHint: 'Liste wechseln',
          titleAccessory: TextButton(
            onPressed: () => accessoryTapCount++,
            child: const Text('AB'),
          ),
        ),
      );

      await tester.tap(find.text('AB'));

      expect((titleTapCount, accessoryTapCount), (0, 1));
    });
  });
}
