import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/color_entry.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Primary',
  type: AppColors,
  path: '[Foundations]/Tokens',
)
Widget primaryColors(BuildContext context) {
  final colors = context.colors;
  return FoundationPage(
    groups: [
      GroupCard(
        title: 'Primary',
        child: Wrap(
          spacing: AppSpacing.space16,
          runSpacing: AppSpacing.space16,
          children: [
            ColorEntry(name: 'primary', color: colors.primary),
            ColorEntry(name: 'onPrimary', color: colors.onPrimary),
            ColorEntry(name: 'primarySoft', color: colors.primarySoft),
            ColorEntry(name: 'primaryText', color: colors.primaryText),
            ColorEntry(name: 'primaryOnInk', color: colors.primaryOnInk),
          ],
        ),
      ),
    ],
  );
}
