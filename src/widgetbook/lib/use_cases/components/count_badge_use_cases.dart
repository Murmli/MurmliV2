import 'package:app/app/ui_kit/components/count_badge.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/demos/specimen_wrap.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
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
Widget digitsCountBadge(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: SpecimenWrap(
    children: [
      for (final count in const [1, 12, 123, 1000])
        StateCell(
          label: '$count',
          child: CountBadge(count: count),
        ),
    ],
  ),
);
