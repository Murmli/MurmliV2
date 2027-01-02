import 'package:app/app/ui_kit/components/inputs/pill_input_field.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

const _longText =
    'Haferflocken kernig aus ökologischem Anbau, glutenfrei, ungesüßt und '
    'ohne Zusatzstoffe, dazu Haselnussmus, Mandeldrink, Leinsamen, Chiasamen, '
    'getrocknete Aprikosen, Rosinen, Walnusskerne und Kokosraspeln für das '
    'Frühstück am Wochenende, wenn die ganze Familie zu Besuch kommt und alle '
    'etwas Warmes essen möchten, bevor es zum Wandern geht';

Widget _field(BuildContext context, {String initialText = '', int? maxLength}) {
  final entry = context.t.shoppingList.entry;
  return Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
    child: Align(
      alignment: AlignmentDirectional.topCenter,
      child: PillInputField(
        hint: entry.hint,
        label: entry.label,
        sendLabel: entry.send,
        attachLabel: entry.attach,
        attachUnavailableHint: context.t.home.comingSoon,
        initialText: initialText,
        maxLength: maxLength,
        onSubmitted: (_) {},
        onLockedTap: context.knobs.boolean(label: 'Locked') ? () {} : null,
      ),
    ),
  );
}

@widgetbook.UseCase(
  name: 'Empty',
  type: PillInputField,
  path: '[Components]/Inputs',
)
Widget emptyPillInputField(BuildContext context) => _field(context);

@widgetbook.UseCase(
  name: 'Typed',
  type: PillInputField,
  path: '[Components]/Inputs',
)
Widget typedPillInputField(BuildContext context) => _field(
  context,
  initialText: context.knobs.string(
    label: 'Text',
    initialValue: sampleEntryText,
  ),
);

@widgetbook.UseCase(
  name: 'Long text',
  type: PillInputField,
  path: '[Components]/Inputs',
)
Widget longTextPillInputField(BuildContext context) =>
    _field(context, initialText: _longText.substring(0, 256), maxLength: 256);
