import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../hooks/use_text_submission.dart';
import '../sheets/overlay_route_settings.dart';
import 'text_input_dialog_frame.dart';

/// Stays open while [onSubmit] runs and shows the error it returns at the
/// field. `null` means the text is accepted.
class AsyncTextInputDialog extends HookWidget {
  const AsyncTextInputDialog({
    required this.title,
    required this.label,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.maxLength,
    required this.onSubmit,
    required this.onCancel,
    this.initialText = '',
    super.key,
  });

  final String title;
  final String label;
  final String confirmLabel;
  final String cancelLabel;
  final String initialText;
  final int maxLength;
  final Future<String?> Function(String text) onSubmit;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final submission = useTextSubmission(onSubmit);
    return TextInputDialogFrame(
      title: title,
      label: label,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      initialText: initialText,
      maxLength: maxLength,
      errorText: submission.errorText,
      isSubmitted: submission.isSubmitting,
      showsProgress: submission.isSubmitting,
      onChanged: (_) => submission.clearError(),
      onSubmit: submission.submit,
      onCancel: onCancel,
    );
  }
}

/// Completes when the dialog has closed, after [onSubmit] accepted a text or
/// the user cancelled.
Future<void> showAsyncTextInputDialog(
  BuildContext context, {
  required String title,
  required String label,
  required String confirmLabel,
  required String cancelLabel,
  required int maxLength,
  required Future<String?> Function(String text) onSubmit,
  String initialText = '',
  RouteSettings? routeSettings,
}) => showDialog<void>(
  context: context,
  routeSettings: overlayRouteSettings(context, routeSettings),
  builder: (dialogContext) {
    final close = closeDialogOnce<void>(dialogContext);
    return AsyncTextInputDialog(
      title: title,
      label: label,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      initialText: initialText,
      maxLength: maxLength,
      onSubmit: (text) async {
        final errorText = await onSubmit(text);
        if (errorText == null) {
          close(null);
        }
        return errorText;
      },
      onCancel: () => close(null),
    );
  },
);
