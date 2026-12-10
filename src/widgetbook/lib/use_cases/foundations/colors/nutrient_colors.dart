import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/color_entry.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Nutrients',
  type: AppColors,
  path: '[Foundations]/Tokens',
)
Widget nutrientColors(BuildContext context) {
  final colors = context.colors;
  return FoundationPage(
    groups: [
      GroupCard(
        title: 'Nutrients',
        child: Wrap(
          spacing: AppSpacing.space16,
          runSpacing: AppSpacing.space16,
          children: [
            ColorEntry(name: 'protein', color: colors.protein),
            ColorEntry(name: 'proteinSoft', color: colors.proteinSoft),
            ColorEntry(name: 'carbohydrate', color: colors.carbohydrate),
            ColorEntry(
              name: 'carbohydrateSoft',
              color: colors.carbohydrateSoft,
            ),
            ColorEntry(name: 'fat', color: colors.fat),
            ColorEntry(name: 'fatSoft', color: colors.fatSoft),
            ColorEntry(name: 'onTarget', color: colors.onTarget),
            ColorEntry(name: 'overTarget', color: colors.overTarget),
          ],
        ),
      ),
    ],
  );
}
