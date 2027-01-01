import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/inputs/pill_input_field.dart';
import '../../models/writing/shopping_limits.dart';

class ShoppingEntryField extends StatelessWidget {
  const ShoppingEntryField({
    required this.placeholder,
    required this.onSubmitted,
    this.initialText = '',
    this.onLockedTap,
    super.key,
  });

  final String placeholder;
  final ValueChanged<String> onSubmitted;
  final String initialText;

  /// Locks the field while set.
  final VoidCallback? onLockedTap;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList;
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
      onLockedTap: onLockedTap,
    );
  }
}
