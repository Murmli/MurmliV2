import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/formatting/hex_code.dart';

class ColorEntry extends StatelessWidget {
  const ColorEntry({required this.name, required this.color, super.key});

  final String name;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    return MergeSemantics(
      child: SizedBox(
        width: 240,
        child: Row(
          children: [
            ExcludeSemantics(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  border: Border.all(color: colors.line),
                  borderRadius: BorderRadius.circular(AppRadius.small),
                ),
                child: const SizedBox.square(dimension: 48),
              ),
            ),
            const SizedBox(width: AppSpacing.space12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: textTheme.labelMedium),
                  const SizedBox(height: AppSpacing.space4),
                  Text(
                    hexCode(color),
                    style: textTheme.bodySmall?.copyWith(
                      color: colors.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
