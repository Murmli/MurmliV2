import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/inputs/pill_input_field.dart';
import '../../../../ui_kit/components/inputs/processing_indicator.dart';
import '../../models/items/pending_shopping_entry.dart';
import '../../models/writing/shopping_limits.dart';

class ShoppingEntryField extends StatelessWidget {
  const ShoppingEntryField({
    required this.pendingEntries,
    required this.placeholder,
    required this.onSubmitted,
    this.initialText = '',
    super.key,
  });

  final List<PendingShoppingEntry> pendingEntries;
  final String placeholder;
  final ValueChanged<String> onSubmitted;
  final String initialText;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList;
    final processingText = pendingEntries.isEmpty
        ? null
        : translations.entry.processing(text: pendingEntries.first.text);
    return PillInputField(
      hint: translations.entry.hint,
      placeholder: placeholder,
      label: translations.entry.label,
      sendLabel: translations.entry.send,
      attachLabel: translations.entry.attach,
      attachUnavailableHint: context.t.home.comingSoon,
      maxLength: maxItemNameLength,
      initialText: initialText,
      onSubmitted: onSubmitted,
      announcement: processingText,
      accessory: processingText == null
          ? null
          : ProcessingIndicator(semanticsLabel: processingText),
    );
  }
}
