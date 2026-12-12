import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _radii = <({String name, double value})>[
  (name: 'small', value: AppRadius.small),
  (name: 'medium', value: AppRadius.medium),
  (name: 'inlineHint', value: AppRadius.inlineHint),
  (name: 'dialogTextField', value: AppRadius.dialogTextField),
  (name: 'iconTile', value: AppRadius.iconTile),
  (name: 'brandMark', value: AppRadius.brandMark),
  (name: 'navigationIndicator', value: AppRadius.navigationIndicator),
  (name: 'listGroup', value: AppRadius.listGroup),
  (name: 'card', value: AppRadius.card),
  (name: 'featureCard', value: AppRadius.featureCard),
  (name: 'navigationTab', value: AppRadius.navigationTab),
  (name: 'navigationBar', value: AppRadius.navigationBar),
];

@widgetbook.UseCase(
  name: 'Scale',
  type: AppRadius,
  path: '[Foundations]/Tokens',
)
Widget radiusScale(BuildContext context) {
  final sortedRadii = [..._radii]
    ..sort((first, second) {
      final byValue = first.value.compareTo(second.value);
      return byValue != 0 ? byValue : first.name.compareTo(second.name);
    });
  return FoundationPage(
    groups: [
      GroupCard(
        title: 'Scale',
        child: Wrap(
          spacing: AppSpacing.space16,
          runSpacing: AppSpacing.space16,
          children: [
            for (final radius in sortedRadii)
              _RadiusEntry(name: radius.name, value: radius.value),
          ],
        ),
      ),
    ],
  );
}

class _RadiusEntry extends StatelessWidget {
  const _RadiusEntry({required this.name, required this.value});

  final String name;
  final double value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    return MergeSemantics(
      child: SizedBox(
        width: 140,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                color: colors.surfaceSecondary,
                border: Border.all(color: colors.line),
                borderRadius: BorderRadius.circular(value),
              ),
              child: const SizedBox(width: 120, height: 120),
            ),
            const SizedBox(height: AppSpacing.space8),
            Text(name, style: textTheme.labelMedium),
            Text(
              '${value.toInt()} px',
              style: textTheme.bodySmall?.copyWith(color: colors.inkSecondary),
            ),
          ],
        ),
      ),
    );
  }
}
