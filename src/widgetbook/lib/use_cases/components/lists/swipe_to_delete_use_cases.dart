import 'package:app/app/features/shopping_list/views/categories/market_category_appearance.dart';
import 'package:app/app/ui_kit/components/count_badge.dart';
import 'package:app/app/ui_kit/components/icon_tile.dart';
import 'package:app/app/ui_kit/components/lists/swipe_to_delete.dart';
import 'package:app/app/ui_kit/components/tiles/category_tile.dart';
import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/app/ui_kit/foundations/app_symbols.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: SwipeToDelete,
  path: '[Components]/Lists',
)
Widget defaultSwipeToDelete(BuildContext context) => const _SwipeDemo();

@widgetbook.UseCase(
  name: 'Right to left',
  type: SwipeToDelete,
  path: '[Components]/Lists',
)
Widget rightToLeftSwipeToDelete(BuildContext context) =>
    const Directionality(textDirection: TextDirection.rtl, child: _SwipeDemo());

class _SwipeDemo extends StatefulWidget {
  const _SwipeDemo();

  @override
  State<_SwipeDemo> createState() => _SwipeDemoState();
}

class _SwipeDemoState extends State<_SwipeDemo> {
  bool _hasRow = true;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: Align(
      alignment: AlignmentDirectional.topStart,
      child: _hasRow
          ? SwipeToDelete(
              onDelete: () async {
                setState(() => _hasRow = false);
                return true;
              },
              child: SizedBox(
                width: double.infinity,
                child: ColoredBox(
                  color: context.colors.surface,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.all(
                      AppSpacing.space12,
                    ),
                    child: Row(
                      children: [
                        CategoryTile(
                          family: openSampleItem.category.tileFamily,
                          iconAsset: openSampleItem.category.iconAsset,
                        ),
                        const SizedBox(width: AppSpacing.space12),
                        Expanded(child: Text(openSampleItem.name)),
                        const SizedBox(width: AppSpacing.space12),
                        const CountBadge(count: 3),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : GestureDetector(
              onTap: () => setState(() => _hasRow = true),
              child: const IconTile(icon: Symbols.restore_rounded),
            ),
    ),
  );
}
