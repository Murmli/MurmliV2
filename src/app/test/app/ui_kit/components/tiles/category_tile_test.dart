import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';
import '../../../../helpers/reduced_motion.dart';

const _iconAsset = 'assets/icons/categories/dairy.svg';

Widget _tile({
  bool isChecked = false,
  CategoryTileSize size = CategoryTileSize.row,
}) => Center(
  child: CategoryTile(
    family: CategoryTileFamily.blue,
    iconAsset: _iconAsset,
    isChecked: isChecked,
    size: size,
  ),
);

double _opacityOf(WidgetTester tester, Finder layer) => tester
    .widget<FadeTransition>(
      find.ancestor(of: layer, matching: find.byType(FadeTransition)).first,
    )
    .opacity
    .value;

void main() {
  group('CategoryTile', () {
    testWidgets(
      'three flips within one fade end on the last state without an error',
      (tester) async {
        await pumpComponent(tester, _tile());
        for (final isChecked in [true, false, true]) {
          await pumpComponent(tester, _tile(isChecked: isChecked));
          await tester.pump(const Duration(milliseconds: 40));
          expect(tester.takeException(), isNull);
        }
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(_opacityOf(tester, find.byIcon(Symbols.check_rounded)), 1);
        expect(_opacityOf(tester, find.byType(SvgPicture)), 0);
      },
    );

    testWidgets('unchecked shows the category icon and hides the check icon', (
      tester,
    ) async {
      await pumpComponent(tester, _tile());

      expect(_opacityOf(tester, find.byType(SvgPicture)), 1);
      expect(_opacityOf(tester, find.byIcon(Symbols.check_rounded)), 0);
    });

    testWidgets('checked shows the check icon and hides the category icon', (
      tester,
    ) async {
      await pumpComponent(tester, _tile(isChecked: true));
      await tester.pumpAndSettle();

      expect(_opacityOf(tester, find.byIcon(Symbols.check_rounded)), 1);
      expect(_opacityOf(tester, find.byType(SvgPicture)), 0);
    });

    testWidgets('checking fades both icons while the change runs', (
      tester,
    ) async {
      await pumpComponent(tester, _tile());
      await pumpComponent(tester, _tile(isChecked: true));
      await tester.pump(const Duration(milliseconds: 50));

      expect(
        _opacityOf(tester, find.byType(SvgPicture)),
        allOf(greaterThan(0), lessThan(1)),
      );
      expect(
        _opacityOf(tester, find.byIcon(Symbols.check_rounded)),
        allOf(greaterThan(0), lessThan(1)),
      );

      await tester.pumpAndSettle();

      expect(_opacityOf(tester, find.byType(SvgPicture)), 0);
    });

    testWidgets('checking changes in the same frame under reduced motion', (
      tester,
    ) async {
      disableAnimations(tester);
      await pumpComponent(tester, _tile());
      await pumpComponent(tester, _tile(isChecked: true));
      await tester.pump();

      expect(_opacityOf(tester, find.byType(SvgPicture)), 0);
      expect(_opacityOf(tester, find.byIcon(Symbols.check_rounded)), 1);
    });

    testWidgets('unchecking brings the category icon back', (tester) async {
      await pumpComponent(tester, _tile(isChecked: true));
      await pumpComponent(tester, _tile());
      await tester.pumpAndSettle();

      expect(_opacityOf(tester, find.byType(SvgPicture)), 1);
      expect(_opacityOf(tester, find.byIcon(Symbols.check_rounded)), 0);
    });

    for (final size in CategoryTileSize.values) {
      testWidgets('${size.name} is a square of its edge', (tester) async {
        await pumpComponent(tester, _tile(size: size));

        expect(
          tester.getSize(find.byType(CategoryTile)),
          Size.square(size.edge),
        );
      });
    }

    testWidgets('adds no semantics node of its own', (tester) async {
      final handle = tester.ensureSemantics();
      await pumpComponent(
        tester,
        Semantics(container: true, label: 'Milk', child: _tile()),
      );

      expect(
        tester.getSemantics(find.bySemanticsLabel('Milk')).childrenCount,
        0,
      );

      handle.dispose();
    });
  });
}
