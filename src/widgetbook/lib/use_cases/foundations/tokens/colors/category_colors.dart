import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/color_entry.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Categories',
  type: AppColors,
  path: '[Foundations]/Tokens',
)
Widget categoryColors(BuildContext context) {
  final colors = context.colors;
  return FoundationPage(
    groups: [
      GroupCard(
        title: 'Categories',
        child: Wrap(
          spacing: AppSpacing.space16,
          runSpacing: AppSpacing.space16,
          children: [
            ColorEntry(name: 'categoryGreen', color: colors.categoryGreen),
            ColorEntry(
              name: 'categoryGreenSoft',
              color: colors.categoryGreenSoft,
            ),
            ColorEntry(name: 'categoryYellow', color: colors.categoryYellow),
            ColorEntry(
              name: 'categoryYellowSoft',
              color: colors.categoryYellowSoft,
            ),
            ColorEntry(name: 'categoryTeal', color: colors.categoryTeal),
            ColorEntry(
              name: 'categoryTealSoft',
              color: colors.categoryTealSoft,
            ),
            ColorEntry(name: 'categoryRed', color: colors.categoryRed),
            ColorEntry(name: 'categoryRedSoft', color: colors.categoryRedSoft),
            ColorEntry(name: 'categoryBrown', color: colors.categoryBrown),
            ColorEntry(
              name: 'categoryBrownSoft',
              color: colors.categoryBrownSoft,
            ),
            ColorEntry(name: 'categoryBlue', color: colors.categoryBlue),
            ColorEntry(
              name: 'categoryBlueSoft',
              color: colors.categoryBlueSoft,
            ),
            ColorEntry(name: 'categoryCyan', color: colors.categoryCyan),
            ColorEntry(
              name: 'categoryCyanSoft',
              color: colors.categoryCyanSoft,
            ),
            ColorEntry(name: 'categoryIndigo', color: colors.categoryIndigo),
            ColorEntry(
              name: 'categoryIndigoSoft',
              color: colors.categoryIndigoSoft,
            ),
            ColorEntry(name: 'categoryPink', color: colors.categoryPink),
            ColorEntry(
              name: 'categoryPinkSoft',
              color: colors.categoryPinkSoft,
            ),
            ColorEntry(name: 'categorySlate', color: colors.categorySlate),
            ColorEntry(
              name: 'categorySlateSoft',
              color: colors.categorySlateSoft,
            ),
            ColorEntry(name: 'categoryLime', color: colors.categoryLime),
            ColorEntry(
              name: 'categoryLimeSoft',
              color: colors.categoryLimeSoft,
            ),
            ColorEntry(name: 'categoryPurple', color: colors.categoryPurple),
            ColorEntry(
              name: 'categoryPurpleSoft',
              color: colors.categoryPurpleSoft,
            ),
          ],
        ),
      ),
    ],
  );
}
