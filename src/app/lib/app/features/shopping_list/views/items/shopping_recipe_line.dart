import 'package:material_ui/material_ui.dart';

import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';

const double _recipeLineSpacing = 6;
const double _recipeSymbolSize = 12;

class ShoppingRecipeLine extends StatelessWidget {
  const ShoppingRecipeLine({required this.recipeName, super.key});

  final String recipeName;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: _recipeLineSpacing,
      children: [
        Icon(
          Symbols.menu_book_rounded,
          size: _recipeSymbolSize,
          color: colors.inkSecondary,
        ),
        Flexible(
          child: Text(
            recipeName,
            style: TextTheme.of(context).labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              height: 14 / 11,
              color: colors.inkSecondary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
