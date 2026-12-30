import 'package:app/app/ui_kit/components/inputs/processing_indicator.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'Default',
  type: ProcessingIndicator,
  path: '[Components]/Inputs',
)
Widget defaultProcessingIndicator(BuildContext context) => Center(
  child: ProcessingIndicator(
    semanticsLabel: context.t.shoppingList.entry.processing(
      text: sampleEntryItemName,
    ),
  ),
);
