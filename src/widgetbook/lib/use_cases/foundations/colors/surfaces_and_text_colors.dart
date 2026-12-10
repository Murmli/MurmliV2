import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/color_entry.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Surfaces and text',
  type: AppColors,
  path: '[Foundations]/Tokens',
)
Widget surfacesAndTextColors(BuildContext context) {
  final colors = context.colors;
  return FoundationPage(
    groups: [
      GroupCard(
        title: 'Surfaces and text',
        child: Wrap(
          spacing: AppSpacing.space16,
          runSpacing: AppSpacing.space16,
          children: [
            ColorEntry(name: 'background', color: colors.background),
            ColorEntry(name: 'surface', color: colors.surface),
            ColorEntry(
              name: 'surfaceSecondary',
              color: colors.surfaceSecondary,
            ),
            ColorEntry(name: 'line', color: colors.line),
            ColorEntry(name: 'ink', color: colors.ink),
            ColorEntry(name: 'inkSecondary', color: colors.inkSecondary),
            ColorEntry(name: 'inkTertiary', color: colors.inkTertiary),
          ],
        ),
      ),
    ],
  );
}
