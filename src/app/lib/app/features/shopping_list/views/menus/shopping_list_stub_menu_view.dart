import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/lists/list_entry.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';

class ShoppingListStubMenuView extends StatelessWidget {
  const ShoppingListStubMenuView({
    required this.onOpenSettings,
    this.debugSection,
    super.key,
  });

  final VoidCallback onOpenSettings;
  final Widget? debugSection;

  @override
  Widget build(BuildContext context) {
    final translations = context.t;
    return BottomSheetFrame(
      title: translations.shoppingList.defaultName,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListEntry(
            variant: ListEntryVariant.menu,
            icon: Symbols.settings_rounded,
            title: translations.settings.title,
            onTap: onOpenSettings,
          ),
          ?debugSection,
        ],
      ),
    );
  }
}
