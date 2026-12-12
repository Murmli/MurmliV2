import 'package:app/app/ui_kit/components/navigation/floating_navigation_bar.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/haptics.dart';
import '../../../../helpers/pump/pump_component.dart';

Future<void> _pumpBar(
  WidgetTester tester, {
  required int selectedIndex,
  required ValueChanged<int> onSelected,
}) => pumpComponent(
  tester,
  Align(
    alignment: AlignmentDirectional.bottomCenter,
    child: FloatingNavigationBar(
      items: const [
        FloatingNavigationItem(icon: Icons.restaurant_menu, label: 'Rezepte'),
        FloatingNavigationItem(
          icon: Icons.calendar_today_outlined,
          label: 'Planer',
        ),
        FloatingNavigationItem(
          icon: Icons.auto_awesome,
          label: 'Chat',
          variant: FloatingNavigationItemVariant.prominent,
        ),
        FloatingNavigationItem(
          icon: Icons.shopping_cart_outlined,
          label: 'Liste',
        ),
        FloatingNavigationItem(
          icon: Icons.local_fire_department_outlined,
          label: 'Kalorien',
        ),
      ],
      selectedIndex: selectedIndex,
      onSelected: onSelected,
    ),
  ),
);

List<BoxShadow> _prominentShadowsOf(WidgetTester tester) =>
    (tester
                .widget<AnimatedContainer>(
                  find.ancestor(
                    of: find.byIcon(Icons.auto_awesome),
                    matching: find.byType(AnimatedContainer),
                  ),
                )
                .decoration!
            as BoxDecoration)
        .boxShadow!;

bool _hasPrimaryTextRing(List<BoxShadow> shadows) => shadows.any(
  (shadow) =>
      shadow.color == AppColors.light.primaryText && shadow.spreadRadius > 0,
);

void main() {
  group('FloatingNavigationBar', () {
    testWidgets('tapping a standard item reports its index', (tester) async {
      int? reportedIndex;
      await _pumpBar(
        tester,
        selectedIndex: 0,
        onSelected: (index) => reportedIndex = index,
      );

      await tester.tap(find.text('Liste'));
      await tester.pump();

      expect(reportedIndex, 3);
    });

    testWidgets('tapping the prominent item reports its index', (tester) async {
      int? reportedIndex;
      await _pumpBar(
        tester,
        selectedIndex: 0,
        onSelected: (index) => reportedIndex = index,
      );

      await tester.tap(find.byIcon(Icons.auto_awesome));
      await tester.pump();

      expect(reportedIndex, 2);
    });

    testWidgets('tapping another item plays a selection click', (tester) async {
      final haptics = recordHaptics(tester);
      await _pumpBar(tester, selectedIndex: 0, onSelected: (_) {});

      await tester.tap(find.text('Liste'));
      await tester.tap(find.byIcon(Icons.auto_awesome));
      await tester.pump();

      expect(haptics, [
        'HapticFeedbackType.selectionClick',
        'HapticFeedbackType.selectionClick',
      ]);
    });

    testWidgets('tapping the selected item plays no haptics', (tester) async {
      final haptics = recordHaptics(tester);
      await _pumpBar(tester, selectedIndex: 3, onSelected: (_) {});

      await tester.tap(find.text('Liste'));
      await tester.pump();

      expect(haptics, isEmpty);
    });

    testWidgets('announces the selected item as a selected button', (
      tester,
    ) async {
      final semanticsHandle = tester.ensureSemantics();
      await _pumpBar(tester, selectedIndex: 0, onSelected: (_) {});

      expect(
        tester.getSemantics(find.bySemanticsLabel('Rezepte')),
        isSemantics(
          label: 'Rezepte',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
        ),
      );
      expect(
        tester.getSemantics(find.bySemanticsLabel('Planer')),
        isSemantics(
          label: 'Planer',
          isButton: true,
          hasSelectedState: true,
          isSelected: false,
        ),
      );

      await _pumpBar(tester, selectedIndex: 2, onSelected: (_) {});

      expect(
        tester.getSemantics(find.bySemanticsLabel('Chat')),
        isSemantics(
          label: 'Chat',
          isButton: true,
          hasSelectedState: true,
          isSelected: true,
        ),
      );
      semanticsHandle.dispose();
    });

    testWidgets('rings the prominent item only while it is selected', (
      tester,
    ) async {
      await _pumpBar(tester, selectedIndex: 2, onSelected: (_) {});
      await tester.pumpAndSettle();

      expect(_hasPrimaryTextRing(_prominentShadowsOf(tester)), isTrue);

      await _pumpBar(tester, selectedIndex: 0, onSelected: (_) {});
      await tester.pumpAndSettle();

      expect(_hasPrimaryTextRing(_prominentShadowsOf(tester)), isFalse);
    });

    testWidgets(
      'announces the label of the prominent item without showing it',
      (tester) async {
        final semanticsHandle = tester.ensureSemantics();
        await _pumpBar(tester, selectedIndex: 0, onSelected: (_) {});

        expect(find.bySemanticsLabel('Chat'), findsOneWidget);
        expect(find.text('Chat'), findsNothing);
        semanticsHandle.dispose();
      },
    );
  });
}
