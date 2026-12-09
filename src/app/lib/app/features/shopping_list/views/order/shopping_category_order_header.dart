import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/round_icon_button.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';

class ShoppingCategoryOrderHeader extends StatelessWidget {
  const ShoppingCategoryOrderHeader({required this.onBack, super.key});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => SafeArea(
    bottom: false,
    child: Padding(
      padding: const EdgeInsetsDirectional.only(
        top: AppSpacing.space24,
        start: AppSpacing.space16,
        end: AppSpacing.space16,
      ),
      child: Row(
        spacing: AppSpacing.space12,
        children: [
          RoundIconButton(
            icon: Icons.arrow_back,
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            onPressed: onBack,
          ),
          Expanded(
            child: Semantics(
              header: true,
              child: Text(
                context.t.shoppingList.menu.sortCategories,
                style: TextTheme.of(context).titleLarge,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
