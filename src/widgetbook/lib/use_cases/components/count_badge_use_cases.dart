import 'package:app/app/ui_kit/components/count_badge.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(name: 'Default', type: CountBadge, path: '[Components]')
Widget defaultCountBadge(BuildContext context) => Center(
  child: Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
    child: CountBadge(
      count: context.knobs.int.slider(
        label: 'Count',
        initialValue: 3,
        min: 0,
        max: 1000,
      ),
    ),
  ),
);

@widgetbook.UseCase(name: 'Digits', type: CountBadge, path: '[Components]')
Widget digitsCountBadge(BuildContext context) => const Center(
  child: Padding(
    padding: EdgeInsetsDirectional.all(AppSpacing.space24),
    child: Wrap(
      spacing: AppSpacing.space12,
      runSpacing: AppSpacing.space12,
      children: [
        CountBadge(count: 1),
        CountBadge(count: 12),
        CountBadge(count: 123),
        CountBadge(count: 1000),
      ],
    ),
  ),
);
