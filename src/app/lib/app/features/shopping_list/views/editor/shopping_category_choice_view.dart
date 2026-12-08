import 'package:flutter/scheduler.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../ui_kit/components/tiles/category_tile.dart';
import '../../models/categories/market_category.dart';
import '../categories/market_category_appearance.dart';
import '../categories/market_category_label.dart';

class ShoppingCategoryChoiceView extends HookWidget {
  const ShoppingCategoryChoiceView({
    required this.order,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<MarketCategory> order;
  final MarketCategory selected;
  final ValueChanged<MarketCategory> onSelected;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    final selectedKey = useMemoized(GlobalKey.new);
    useEffect(() {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        final selectedContext = selectedKey.currentContext;
        if (selectedContext != null && selectedContext.mounted) {
          Scrollable.ensureVisible(
            selectedContext,
            alignment: 0.5,
            duration: Duration.zero,
          );
        }
      });
      return null;
    }, const []);
    return BottomSheetFrame(
      title: translations.shoppingList.editor.categorySheetTitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (index, category) in order.indexed) ...[
            if (index > 0) const Divider(),
            ListEntry(
              key: category == selected ? selectedKey : null,
              variant: ListEntryVariant.menu,
              leading: CategoryTile(
                family: category.tileFamily,
                iconAsset: category.iconAsset,
                size: CategoryTileSize.alternative,
              ),
              title: marketCategoryLabel(translations, category),
              isSelected: category == selected,
              onTap: () => onSelected(category),
            ),
          ],
        ],
      ),
    );
  }
}
