import 'package:app/app/features/shopping_list/models/items/pending_shopping_entry.dart';
import 'package:app/app/features/shopping_list/views/entry/shopping_entry_field.dart';
import 'package:app/app/ui_kit/foundations/app_spacing.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_items.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _field(
  BuildContext context, {
  int checkedCount = 0,
  int totalCount = 0,
  List<PendingShoppingEntry> pendingEntries = const [],
  String initialText = '',
}) => Padding(
  padding: const EdgeInsetsDirectional.all(AppSpacing.screenMargin),
  child: Align(
    alignment: AlignmentDirectional.topCenter,
    child: ShoppingEntryField(
      key: ValueKey(initialText),
      checkedCount: checkedCount,
      totalCount: totalCount,
      pendingEntries: pendingEntries,
      placeholder: context.t.shoppingList.entry.examples.first,
      initialText: initialText,
      onSubmitted: (_) {},
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Empty',
  type: ShoppingEntryField,
  path: '[Features]/Shopping list/Entry',
)
Widget emptyShoppingEntryField(BuildContext context) => _field(context);

@widgetbook.UseCase(
  name: 'Typed',
  type: ShoppingEntryField,
  path: '[Features]/Shopping list/Entry',
)
Widget typedShoppingEntryField(BuildContext context) => _field(
  context,
  checkedCount: 2,
  totalCount: 16,
  initialText: context.knobs.string(
    label: 'Text',
    initialValue: sampleEntryText,
  ),
);

@widgetbook.UseCase(
  name: 'Progress',
  type: ShoppingEntryField,
  path: '[Features]/Shopping list/Entry',
)
Widget progressShoppingEntryField(BuildContext context) =>
    _field(context, checkedCount: 2, totalCount: 16);

@widgetbook.UseCase(
  name: 'Parsing',
  type: ShoppingEntryField,
  path: '[Features]/Shopping list/Entry',
)
Widget parsingShoppingEntryField(BuildContext context) => _field(
  context,
  checkedCount: 2,
  totalCount: 16,
  pendingEntries: const [
    PendingShoppingEntry(
      id: 'entry',
      listId: 'list',
      text: sampleEntryItemName,
    ),
  ],
);
