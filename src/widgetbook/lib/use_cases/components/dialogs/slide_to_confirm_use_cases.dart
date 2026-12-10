import 'package:app/app/ui_kit/components/dialogs/slide_to_confirm.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: SlideToConfirm,
  path: '[Components]/Dialogs',
)
Widget defaultSlideToConfirm(BuildContext context) => Center(
  child: SizedBox(
    width: 280,
    child: SlideToConfirm(
      label: context.t.settings.account.deleteDialog.slideToDelete,
      onConfirmed: () {},
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Long label',
  type: SlideToConfirm,
  path: '[Components]/Dialogs',
)
Widget longLabelSlideToConfirm(BuildContext context) => Center(
  child: SizedBox(
    width: 280,
    child: SlideToConfirm(
      label: context.knobs.string(
        label: 'Label',
        initialValue: context.t.settings.account.deleteDialog.message,
      ),
      onConfirmed: () {},
    ),
  ),
);
