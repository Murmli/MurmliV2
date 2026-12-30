import 'package:material_ui/material_ui.dart';

import '../sheets/close_overlay_once.dart';
import '../sheets/overlay_route_settings.dart';
import 'dialog_frame.dart';

class ConfirmationDialog extends StatelessWidget {
  const ConfirmationDialog({
    required this.icon,
    required this.title,
    required this.message,
    required this.cancelLabel,
    required this.confirmLabel,
    required this.onConfirm,
    required this.onCancel,
    this.tone = DialogTone.brand,
    super.key,
  });

  final IconData icon;
  final DialogTone tone;
  final String title;
  final String message;
  final String cancelLabel;
  final String confirmLabel;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => DialogFrame(
    icon: icon,
    tone: tone,
    title: title,
    message: message,
    cancelLabel: cancelLabel,
    onCancel: onCancel,
    primaryAction: FilledButton(
      onPressed: onConfirm,
      child: Text(confirmLabel),
    ),
  );
}

Future<bool> showConfirmationDialog(
  BuildContext context, {
  required IconData icon,
  required String title,
  required String message,
  required String cancelLabel,
  required String confirmLabel,
  DialogTone tone = DialogTone.brand,
  RouteSettings? routeSettings,
}) async {
  final close = closeOverlayOnce<bool>();
  return await showDialog<bool>(
        context: context,
        routeSettings: overlayRouteSettings(context, routeSettings),
        builder: (dialogContext) => ConfirmationDialog(
          icon: icon,
          tone: tone,
          title: title,
          message: message,
          cancelLabel: cancelLabel,
          confirmLabel: confirmLabel,
          onConfirm: () => close(dialogContext, true),
          onCancel: () => close(dialogContext, false),
        ),
      ) ??
      false;
}
