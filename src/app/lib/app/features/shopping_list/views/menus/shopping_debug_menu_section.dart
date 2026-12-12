import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/components/lists/section_label.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/writing/shopping_limits.dart';

class ShoppingDebugMenuSection extends StatelessWidget {
  const ShoppingDebugMenuSection({
    this.onAddSampleItems,
    this.onFillList,
    super.key,
  });

  final VoidCallback? onAddSampleItems;
  final VoidCallback? onFillList;

  @override
  Widget build(BuildContext context) {
    final menuTranslations = context.t.shoppingList.menu;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(
          text: menuTranslations.sectionDevelopment,
          hasDivider: true,
        ),
        ListEntry(
          variant: ListEntryVariant.menu,
          icon: Symbols.playlist_add_rounded,
          title: menuTranslations.addSampleItems,
          isEnabled: onAddSampleItems != null,
          onTap: onAddSampleItems,
        ),
        ListEntry(
          variant: ListEntryVariant.menu,
          icon: Symbols.format_list_numbered_rounded,
          title: menuTranslations.fillList(max: maxItemsPerList),
          isEnabled: onFillList != null,
          onTap: onFillList,
        ),
      ],
    );
  }
}
