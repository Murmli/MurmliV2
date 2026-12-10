import 'package:app/app/ui_kit/components/lists/section_label.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _label(BuildContext context, {required bool hasDivider}) => Padding(
  padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
  child: SectionLabel(
    text: context.knobs.string(
      label: 'Text',
      initialValue: context.t.shoppingList.menu.sectionCleanup,
    ),
    hasDivider: hasDivider,
  ),
);

@widgetbook.UseCase(
  name: 'Default',
  type: SectionLabel,
  path: '[Components]/Lists',
)
Widget defaultSectionLabel(BuildContext context) =>
    _label(context, hasDivider: false);

@widgetbook.UseCase(
  name: 'With divider',
  type: SectionLabel,
  path: '[Components]/Lists',
)
Widget withDividerSectionLabel(BuildContext context) =>
    _label(context, hasDivider: true);
