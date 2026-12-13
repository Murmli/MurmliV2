import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/lists/placeholder_rows.dart';
import '../../../../ui_kit/components/notices/inline_notice.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';

const _placeholderRowCount = 6;

class ShoppingListLoadingView extends StatelessWidget {
  const ShoppingListLoadingView({required this.isOffline, super.key});

  final bool isOffline;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList.loading;
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
      child: isOffline
          ? Column(
              children: [
                InlineNotice(
                  icon: Symbols.cloud_off_rounded,
                  title: translations.offlineTitle,
                  message: translations.offline,
                  tone: InlineNoticeTone.info,
                ),
                const SizedBox(height: AppSpacing.space16),
                const PlaceholderRows(
                  count: _placeholderRowCount,
                  isAnimated: false,
                ),
              ],
            )
          // The title is only announced; the placeholder rows show the loading.
          : Semantics(
              liveRegion: true,
              label: translations.title,
              child: const PlaceholderRows(count: _placeholderRowCount),
            ),
    );
  }
}
