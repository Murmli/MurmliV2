import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/inputs/pill_input_field.dart';
import '../../../../ui_kit/components/inputs/progress_pill.dart';
import '../../../../ui_kit/components/motion/success_glow.dart';
import '../../models/items/pending_shopping_entry.dart';
import '../../models/writing/shopping_limits.dart';

class ShoppingEntryField extends StatelessWidget {
  const ShoppingEntryField({
    required this.checkedCount,
    required this.totalCount,
    required this.pendingEntries,
    required this.placeholder,
    required this.onSubmitted,
    this.initialText = '',
    super.key,
  });

  final int checkedCount;
  final int totalCount;
  final List<PendingShoppingEntry> pendingEntries;
  final String placeholder;
  final ValueChanged<String> onSubmitted;
  final String initialText;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList;
    final isProcessing = pendingEntries.isNotEmpty;
    final processingText = isProcessing
        ? translations.entry.processing(text: pendingEntries.first.text)
        : null;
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
      accessory: totalCount > 0 || isProcessing
          ? SuccessGlow(
              isActive: !isProcessing && checkedCount == totalCount,
              child: ProgressPill(
                checkedCount: checkedCount,
                totalCount: totalCount,
                isProcessing: isProcessing,
                semanticsLabel:
                    processingText ??
                    translations.progress(
                      checked: checkedCount,
                      total: totalCount,
                    ),
              ),
            )
          : null,
    );
  }
}
