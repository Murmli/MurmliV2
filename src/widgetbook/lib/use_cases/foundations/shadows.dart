import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:murmli_widgetbook/support/hex_code.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Shadows',
  type: AppColors,
  path: '[Foundations]/Tokens',
)
Widget shadowLevels(BuildContext context) {
  final colors = context.colors;
  return FoundationPage(
    groups: [
      GroupCard(
        title: 'Shadows',
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: colors.background,
            borderRadius: BorderRadius.circular(AppRadius.small),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.all(AppSpacing.space32),
            child: Wrap(
              spacing: AppSpacing.space32,
              runSpacing: AppSpacing.space32,
              children: [
                const _ShadowLevel(name: 'Flat', shadows: []),
                _ShadowLevel(name: 'cardShadow', shadows: colors.cardShadow),
                _ShadowLevel(
                  name: 'navigationShadow',
                  shadows: colors.navigationShadow,
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

class _ShadowLevel extends StatelessWidget {
  const _ShadowLevel({required this.name, required this.shadows});

  final String name;
  final List<BoxShadow> shadows;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    final captionStyle = textTheme.bodySmall?.copyWith(
      color: colors.inkSecondary,
    );
    return SizedBox(
      width: 160,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(AppRadius.card),
              boxShadow: shadows,
            ),
            child: const SizedBox(width: 160, height: 96),
          ),
          const SizedBox(height: AppSpacing.space12),
          Text(name, style: textTheme.labelMedium),
          const SizedBox(height: AppSpacing.space4),
          if (shadows.isEmpty) Text('none', style: captionStyle),
          for (final shadow in shadows)
            Padding(
              padding: const EdgeInsetsDirectional.only(
                bottom: AppSpacing.space4,
              ),
              child: Text(_describe(shadow), style: captionStyle),
            ),
        ],
      ),
    );
  }

  String _describe(BoxShadow shadow) =>
      'offset ${_number(shadow.offset.dx)}, ${_number(shadow.offset.dy)}, '
      'blur ${_number(shadow.blurRadius)}, '
      'spread ${_number(shadow.spreadRadius)}, ${hexCode(shadow.color)}';

  String _number(double value) =>
      value == value.roundToDouble() ? value.toInt().toString() : '$value';
}
