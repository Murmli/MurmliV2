import 'package:material_ui/material_ui.dart';

import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../../../ui_kit/foundations/app_typography.dart';

class ShoppingRecipeLine extends StatelessWidget {
  const ShoppingRecipeLine({required this.recipeName, super.key});

  final String recipeName;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: AppSpacing.space4,
      children: [
        Icon(
          Symbols.menu_book_rounded,
          size: AppTypography.rowDetail.fontSize,
          color: colors.inkSecondary,
        ),
        Flexible(
          child: Text(
            recipeName,
            style: AppTypography.rowDetail.copyWith(color: colors.inkSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
