import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import '../inputs/labeled_text_field.dart';
import 'dialog_frame.dart';

const _progressIndicatorSize = 20.0;

/// The part that all dialogs with one text field share. The primary action is
/// enabled once the trimmed text is neither empty nor equal to [initialText].
class TextInputDialogFrame extends HookWidget {
  const TextInputDialogFrame({
    required this.title,
    required this.label,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.maxLength,
    required this.isSubmitted,
    required this.onSubmit,
    required this.onCancel,
    this.hint,
    this.initialText = '',
    this.errorText,
    this.showsProgress = false,
    this.onChanged,
    super.key,
  });

  final String title;
  final String label;
  final String? hint;
  final String confirmLabel;
  final String cancelLabel;
  final String initialText;
  final int maxLength;
  final String? errorText;
  final bool isSubmitted;
  final bool showsProgress;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String> onSubmit;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final controller = useTextEditingController.fromValue(
      TextEditingValue(
        text: initialText,
        selection: TextSelection(
          baseOffset: 0,
          extentOffset: initialText.length,
        ),
      ),
    );
    useListenable(controller);
    final hint = this.hint;

    final text = controller.text.trim();
    final canSubmit =
        text.isNotEmpty && text != initialText.trim() && !isSubmitted;

    void submit() {
      if (canSubmit) {
        onSubmit(text);
      }
    }

    return DialogFrame(
      title: title,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.space12,
        children: [
          LabeledTextField(
            label: label,
            controller: controller,
            autofocus: true,
            maxLength: maxLength,
            errorText: errorText,
            textInputAction: TextInputAction.done,
            onChanged: onChanged,
            onSubmitted: (_) => submit(),
          ),
          if (hint != null)
            Text(
              hint,
              style: TextTheme.of(context).labelLarge?.copyWith(
                color: context.colors.inkSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
        ],
      ),
      primaryAction: FilledButton(
        onPressed: canSubmit ? submit : null,
        child: showsProgress
            ? const SizedBox.square(
                dimension: _progressIndicatorSize,
                child: CircularProgressIndicator(),
              )
            : Text(confirmLabel),
      ),
      cancelLabel: cancelLabel,
      onCancel: onCancel,
    );
  }
}

/// Returns a function that closes the dialog of [dialogContext] once.
void Function(T? value) closeDialogOnce<T>(BuildContext dialogContext) {
  var isClosed = false;
  return (value) {
    // Submit and cancel in one frame, or a tap during the closing
    // animation, must never pop the route below the dialog.
    if (isClosed ||
        !dialogContext.mounted ||
        !(ModalRoute.of(dialogContext)?.isCurrent ?? false)) {
      return;
    }
    isClosed = true;
    Navigator.of(dialogContext).pop(value);
  };
}
