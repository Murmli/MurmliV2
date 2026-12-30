import 'package:app/app/ui_kit/components/navigation/subpage_scaffold.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: SubpageScaffold,
  path: '[Components]/Navigation',
)
Widget defaultSubpageScaffold(BuildContext context) => SubpageScaffold(
  title: context.t.settings.title,
  onBack: () {},
  body: Center(child: Text(context.t.settings.about.section)),
);
