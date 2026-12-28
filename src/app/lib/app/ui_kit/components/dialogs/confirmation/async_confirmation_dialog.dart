import 'package:material_ui/material_ui.dart';

import '../../notices/inline_notice.dart';
import '../../sheets/close_overlay_once.dart';
import '../../sheets/overlay_route_settings.dart';
import '../dialog_frame.dart';

const _progressIndicatorSize = 20.0;

/// Stays open while the confirmed action runs and shows its progress and, as
/// [notice], why it did not work out.
class AsyncConfirmationDialog extends StatelessWidget {
  const AsyncConfirmationDialog({
    required this.icon,
    required this.title,
    required this.message,
    required this.cancelLabel,
    required this.confirmLabel,
    required this.onConfirm,
    required this.onCancel,
    this.tone = DialogTone.brand,
    this.progressText,
    this.notice,
    super.key,
  });

  final IconData icon;
  final DialogTone tone;
  final String title;
  final String message;
  final String cancelLabel;
  final String confirmLabel;
  final VoidCallback onConfirm;

  /// Without it the person cannot close the dialog, also not with the barrier
  /// or the back gesture.
  final VoidCallback? onCancel;

  /// Non-null while the action runs; it cannot be confirmed again then.
  final String? progressText;
  final InlineNotice? notice;

  @override
  Widget build(BuildContext context) {
    final progressText = this.progressText;
    return PopScope(
      canPop: onCancel != null,
      child: DialogFrame(
        icon: icon,
        tone: tone,
        title: title,
        message: message,
        content:
            notice ??
            (progressText == null
                ? null
                : Semantics(liveRegion: true, child: Text(progressText))),
        cancelLabel: cancelLabel,
        onCancel: onCancel,
        primaryAction: FilledButton(
          onPressed: progressText == null ? onConfirm : null,
          child: progressText == null
              ? Text(confirmLabel)
              : const SizedBox.square(
                  dimension: _progressIndicatorSize,
                  child: CircularProgressIndicator(),
                ),
        ),
      ),
    );
  }
}

/// [builder] gets a `close` that closes only this dialog and only once.
/// [onClosing] runs as soon as the dialog starts to close, whatever closes it.
Future<void> showAsyncConfirmationDialog(
  BuildContext context, {
  required Widget Function(BuildContext context, VoidCallback close) builder,
  VoidCallback? onClosing,
  RouteSettings? routeSettings,
}) {
  final close = closeOverlayOnce<void>();
  return showDialog<void>(
    context: context,
    routeSettings: overlayRouteSettings(context, routeSettings),
    builder: (dialogContext) => PopScope(
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          onClosing?.call();
        }
      },
      child: builder(dialogContext, () => close(dialogContext, null)),
    ),
  );
}
