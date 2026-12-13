import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../foundations/app_colors.dart';
import '../../foundations/app_spacing.dart';
import '../inputs/labeled_text_field.dart';
import '../sheets/overlay_route_settings.dart';
import 'dialog_frame.dart';

class TextInputDialog extends HookWidget {
  const TextInputDialog({
    required this.title,
    required this.label,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.maxLength,
    required this.onSubmit,
    required this.onCancel,
    this.hint,
    this.initialText = '',
    super.key,
  });

  final String title;
  final String label;
  final String? hint;
  final String confirmLabel;
  final String cancelLabel;
  final String initialText;
  final int maxLength;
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
    final isSubmitted = useState(false);
    final hint = this.hint;

    final text = controller.text.trim();
    final canSubmit =
        text.isNotEmpty && text != initialText.trim() && !isSubmitted.value;

    void submit() {
      if (!canSubmit || isSubmitted.value) {
        return;
      }
      isSubmitted.value = true;
      onSubmit(text);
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
            textInputAction: TextInputAction.done,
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
        child: Text(confirmLabel),
      ),
      cancelLabel: cancelLabel,
      onCancel: onCancel,
    );
  }
}

Future<String?> showTextInputDialog(
  BuildContext context, {
  required String title,
  required String label,
  required String confirmLabel,
  required String cancelLabel,
  required int maxLength,
  String? hint,
  String initialText = '',
  RouteSettings? routeSettings,
}) {
  var isClosed = false;
  return showDialog<String>(
    context: context,
    routeSettings: overlayRouteSettings(context, routeSettings),
    builder: (dialogContext) {
      void close(String? value) {
        // Submit and cancel in one frame, or a tap during the closing
        // animation, must never pop the route below the dialog.
        if (isClosed ||
            !dialogContext.mounted ||
            !(ModalRoute.of(dialogContext)?.isCurrent ?? false)) {
          return;
        }
        isClosed = true;
        Navigator.of(dialogContext).pop(value);
      }

      return TextInputDialog(
        title: title,
        label: label,
        hint: hint,
        confirmLabel: confirmLabel,
        cancelLabel: cancelLabel,
        initialText: initialText,
        maxLength: maxLength,
        onSubmit: close,
        onCancel: () => close(null),
      );
    },
  );
}
