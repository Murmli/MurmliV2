import 'package:app/app/ui_kit/components/inputs/pill_input_field.dart';
import 'package:app/app/ui_kit/components/inputs/progress_pill.dart';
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

Widget _field(
  BuildContext context, {
  Widget? accessory,
  String? announcement,
  String initialText = '',
  int? maxLength,
}) {
  final entry = context.t.shoppingList.entry;
  return Padding(
    padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
    child: Align(
      alignment: AlignmentDirectional.topCenter,
      child: PillInputField(
        key: ValueKey(initialText),
        hint: entry.hint,
        label: entry.label,
        sendLabel: entry.send,
        attachLabel: entry.attach,
        attachUnavailableHint: context.t.home.comingSoon,
        accessory: accessory,
        announcement: announcement,
        initialText: initialText,
        maxLength: maxLength,
        onSubmitted: (_) {},
      ),
    ),
  );
}

Widget _pill(BuildContext context, {bool isProcessing = false}) {
  final translations = context.t.shoppingList;
  return ProgressPill(
    checkedCount: 2,
    totalCount: 16,
    isProcessing: isProcessing,
    semanticsLabel: isProcessing
        ? translations.entry.processing(text: sampleEntryItemName)
        : translations.progress(checked: 2, total: 16),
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
  name: 'With progress pill',
  type: PillInputField,
  path: '[Components]/Inputs',
)
Widget withProgressPillPillInputField(BuildContext context) =>
    _field(context, accessory: _pill(context));

@widgetbook.UseCase(
  name: 'Processing',
  type: PillInputField,
  path: '[Components]/Inputs',
)
Widget processingPillInputField(BuildContext context) => _field(
  context,
  accessory: _pill(context, isProcessing: true),
  announcement: context.t.shoppingList.entry.processing(
    text: sampleEntryItemName,
  ),
);

@widgetbook.UseCase(
  name: 'Long text',
  type: PillInputField,
  path: '[Components]/Inputs',
)
Widget longTextPillInputField(BuildContext context) =>
    _field(context, initialText: _longText.substring(0, 256), maxLength: 256);
