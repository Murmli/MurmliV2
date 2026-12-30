import 'package:app/app/ui_kit/components/people/person_circle.dart';
import 'package:app/app/ui_kit/components/people/person_circle_row.dart';
import 'package:app/app/ui_kit/foundations/app_person_colors.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_members.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: PersonCircleRow,
  path: '[Components]/People',
)
Widget defaultPersonCircleRow(BuildContext context) {
  final names = [
    for (final member in sampleMembers(maxSampleMemberCount)) member.name,
  ];
  return Material(
    type: MaterialType.transparency,
    child: Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: context.knobs.double.slider(
            label: 'Width',
            initialValue: 160,
            min: 60,
            max: 320,
          ),
        ),
        child: PersonCircleRow(
          circles: [
            for (final (index, name) in names.indexed)
              PersonCircle(name: name, color: PersonColor.at(index)),
          ],
          semanticLabel: names.join(', '),
          onTap: context.knobs.boolean(label: 'Tappable', initialValue: true)
              ? () {}
              : null,
        ),
      ),
    ),
  );
}
