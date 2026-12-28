import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../sheets/close_overlay_once.dart';
import '../sheets/overlay_route_settings.dart';
import 'text_input_dialog_frame.dart';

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
    final isSubmitted = useState(false);
    return TextInputDialogFrame(
      title: title,
      label: label,
      hint: hint,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      initialText: initialText,
      maxLength: maxLength,
      isSubmitted: isSubmitted.value,
      onSubmit: (text) {
        if (isSubmitted.value) {
          return;
        }
        isSubmitted.value = true;
        onSubmit(text);
      },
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
  final close = closeOverlayOnce<String>();
  return showDialog<String>(
    context: context,
    routeSettings: overlayRouteSettings(context, routeSettings),
    builder: (dialogContext) => TextInputDialog(
      title: title,
      label: label,
      hint: hint,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      initialText: initialText,
      maxLength: maxLength,
      onSubmit: (text) => close(dialogContext, text),
      onCancel: () => close(dialogContext, null),
    ),
  );
}
