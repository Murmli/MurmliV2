import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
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

void main() {
  group('CategoryTile', () {
    testWidgets('unchecked shows the category icon and no check icon', (
      tester,
    ) async {
      await pumpComponent(tester, _tile());

      expect(find.byType(SvgPicture), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsNothing);
    });

    testWidgets('checked shows the check icon instead of the category icon', (
      tester,
    ) async {
      await pumpComponent(tester, _tile(isChecked: true));
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
      expect(find.byType(SvgPicture), findsNothing);
    });

    testWidgets('checking keeps the category icon while the change runs', (
      tester,
    ) async {
      await pumpComponent(tester, _tile());
      await pumpComponent(tester, _tile(isChecked: true));
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.byType(SvgPicture), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);

      await tester.pumpAndSettle();

      expect(find.byType(SvgPicture), findsNothing);
    });

    testWidgets('checking changes in the same frame under reduced motion', (
      tester,
    ) async {
      disableAnimations(tester);
      await pumpComponent(tester, _tile());
      await pumpComponent(tester, _tile(isChecked: true));
      await tester.pump();

      expect(find.byType(SvgPicture), findsNothing);
      expect(find.byIcon(Icons.check_rounded), findsOneWidget);
    });

    testWidgets('unchecking brings the category icon back', (tester) async {
      await pumpComponent(tester, _tile(isChecked: true));
      await pumpComponent(tester, _tile());
      await tester.pumpAndSettle();

      expect(find.byType(SvgPicture), findsOneWidget);
      expect(find.byIcon(Icons.check_rounded), findsNothing);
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
