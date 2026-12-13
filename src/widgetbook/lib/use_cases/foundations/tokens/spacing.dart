import 'package:app/app/ui_kit/foundations/app_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/foundation_page.dart';
import 'package:murmli_widgetbook/support/group_card.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _scale = <({String name, double value})>[
  (name: 'space4', value: AppSpacing.space4),
  (name: 'space8', value: AppSpacing.space8),
  (name: 'space12', value: AppSpacing.space12),
  (name: 'space16', value: AppSpacing.space16),
  (name: 'space20', value: AppSpacing.space20),
  (name: 'space24', value: AppSpacing.space24),
  (name: 'space32', value: AppSpacing.space32),
];

final _screenMarginCaption =
    '= ${_scale.firstWhere((step) => step.value == AppSpacing.screenMargin).name}';

@widgetbook.UseCase(
  name: 'Scale',
  type: AppSpacing,
  path: '[Foundations]/Tokens',
)
Widget spacingScale(BuildContext context) => FoundationPage(
  groups: [
    GroupCard(
      title: 'Scale',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final step in _scale) ...[
            _SpacingRow(
              name: step.name,
              caption: '${step.value.toInt()} px',
              gap: step.value,
            ),
            const SizedBox(height: AppSpacing.space12),
          ],
          _SpacingRow(
            name: 'screenMargin',
            caption: _screenMarginCaption,
            gap: AppSpacing.screenMargin,
          ),
        ],
      ),
    ),
  ],
);

class _SpacingRow extends StatelessWidget {
  const _SpacingRow({
    required this.name,
    required this.caption,
    required this.gap,
  });

  final String name;
  final String caption;
  final double gap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = TextTheme.of(context);
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(name, style: textTheme.labelMedium),
          Text(
            caption,
            style: textTheme.bodySmall?.copyWith(color: colors.inkSecondary),
          ),
          const SizedBox(height: AppSpacing.space4),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              _GapBox(color: colors.surfaceSecondary),
              SizedBox(width: gap),
              _GapBox(color: colors.surfaceSecondary),
            ],
          ),
        ],
      ),
    );
  }
}

class _GapBox extends StatelessWidget {
  const _GapBox({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(AppRadius.small / 2),
    ),
    child: const SizedBox(width: 32, height: 32),
  );
}
