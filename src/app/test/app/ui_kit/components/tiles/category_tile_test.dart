import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../helpers/pump/pump_component.dart';

const _iconAsset = 'assets/icons/categories/dairy.svg';

Widget _tile({CategoryTileSize size = CategoryTileSize.row}) => Center(
  child: CategoryTile(
    family: CategoryTileFamily.blue,
    iconAsset: _iconAsset,
    size: size,
  ),
);

void main() {
  group('CategoryTile', () {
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
