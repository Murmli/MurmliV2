import 'package:app/app/ui_kit/components/people/person_circle.dart';
import 'package:app/app/ui_kit/foundations/app_person_colors.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_members.dart';
import 'package:murmli_widgetbook/support/state_cell.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: PersonCircle,
  path: '[Components]/People',
)
Widget defaultPersonCircle(BuildContext context) => Center(
  child: PersonCircle(
    name: context.knobs.string(
      label: 'Name',
      initialValue: sampleMembers(2).last.name,
    ),
    color: PersonColor.orange,
  ),
);

@widgetbook.UseCase(
  name: 'Colors and states',
  type: PersonCircle,
  path: '[Components]/People',
)
Widget statesPersonCircle(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: Wrap(
    spacing: AppSpacing.space16,
    runSpacing: AppSpacing.space16,
    children: [
      for (final color in PersonColor.values)
        StateCell(
          label: color.name,
          child: PersonCircle(name: color.name, color: color),
        ),
      const StateCell(
        label: 'Without color',
        child: PersonCircle(name: 'Mira'),
      ),
      const StateCell(
        label: 'Without name',
        child: PersonCircle(name: '', color: PersonColor.skyBlue),
      ),
      const StateCell(label: 'More', child: PersonCircle.more(12)),
    ],
  ),
);

@widgetbook.UseCase(
  name: 'Small',
  type: PersonCircle,
  path: '[Components]/People',
)
Widget smallPersonCircle(BuildContext context) => SingleChildScrollView(
  padding: const EdgeInsetsDirectional.all(AppSpacing.space24),
  child: Wrap(
    spacing: AppSpacing.space16,
    runSpacing: AppSpacing.space16,
    children: [
      for (final color in PersonColor.values)
        StateCell(
          label: color.name,
          child: PersonCircle(
            name: color.name,
            color: color,
            size: PersonCircleSize.small,
          ),
        ),
      const StateCell(
        label: 'Without name',
        child: PersonCircle(
          name: '',
          color: PersonColor.skyBlue,
          size: PersonCircleSize.small,
        ),
      ),
    ],
  ),
);
