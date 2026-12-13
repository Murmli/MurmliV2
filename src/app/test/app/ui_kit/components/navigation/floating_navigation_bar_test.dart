import 'package:app/app/ui_kit/components/navigation/floating_navigation_bar.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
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
        FloatingNavigationItem(
          icon: Symbols.restaurant_menu_rounded,
          label: 'Rezepte',
        ),
        FloatingNavigationItem(
          icon: Symbols.calendar_today_rounded,
          label: 'Planer',
        ),
        FloatingNavigationItem(
          icon: Symbols.auto_awesome_rounded,
          label: 'Chat',
          variant: FloatingNavigationItemVariant.prominent,
        ),
        FloatingNavigationItem(
          icon: Symbols.shopping_cart_rounded,
          label: 'Liste',
        ),
        FloatingNavigationItem(
          icon: Symbols.local_fire_department_rounded,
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
                    of: find.byIcon(Symbols.auto_awesome_rounded),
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

      await tester.tap(find.byIcon(Symbols.auto_awesome_rounded));
      await tester.pump();

      expect(reportedIndex, 2);
    });

    testWidgets('tapping another item plays a selection click', (tester) async {
      final haptics = recordHaptics(tester);
      await _pumpBar(tester, selectedIndex: 0, onSelected: (_) {});

      await tester.tap(find.text('Liste'));
      await tester.tap(find.byIcon(Symbols.auto_awesome_rounded));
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

    testWidgets('stops growing the labels beyond 130 percent text scale', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pumpBar(tester, selectedIndex: 0, onSelected: (_) {});

      final labelTextScaler = MediaQuery.textScalerOf(
        tester.element(find.text('Rezepte')),
      );

      expect(labelTextScaler.scale(10), closeTo(13, 0.001));
    });

    testWidgets(
      'shows the label of the prominent item below its button in line with the standard labels',
      (tester) async {
        await _pumpBar(tester, selectedIndex: 0, onSelected: (_) {});

        final chatLabel = find.text('Chat');
        expect(
          tester.getTopLeft(chatLabel).dy,
          greaterThanOrEqualTo(
            tester.getBottomLeft(find.byIcon(Symbols.auto_awesome_rounded)).dy,
          ),
        );
        expect(
          tester.getCenter(chatLabel).dy,
          tester.getCenter(find.text('Rezepte')).dy,
        );
      },
    );

    testWidgets('tapping the label of the prominent item reports its index', (
      tester,
    ) async {
      int? reportedIndex;
      await _pumpBar(
        tester,
        selectedIndex: 0,
        onSelected: (index) => reportedIndex = index,
      );

      await tester.tap(find.text('Chat'));
      await tester.pump();

      expect(reportedIndex, 2);
    });
  });
}
