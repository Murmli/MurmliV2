import 'package:app/app/ui_kit/components/motion/countdown_builder.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: CountdownBuilder,
  path: '[Components]/Motion',
)
Widget defaultCountdownBuilder(BuildContext context) => Center(
  child: CountdownBuilder(
    remaining: Duration(
      seconds: context.knobs.int.slider(
        label: 'Seconds',
        initialValue: 20,
        min: 1,
        max: 60,
      ),
    ),
    onExpired: () {},
    builder: (context, remaining) =>
        Text('${remaining.inSeconds}', style: TextTheme.of(context).titleLarge),
  ),
);
