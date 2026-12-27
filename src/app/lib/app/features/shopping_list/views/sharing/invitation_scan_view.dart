import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/inputs/labeled_text_field.dart';
import '../../../../ui_kit/components/notices/inline_notice.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../../../ui_kit/foundations/app_colors.dart';
import '../../../../ui_kit/foundations/app_spacing.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../../../ui_kit/foundations/themes/buttons/compact_filled_button_theme.dart';
import '../../models/sharing/invitation_camera_status.dart';

const _maximumCameraSize = 280.0;

class InvitationScanView extends HookWidget {
  const InvitationScanView({
    required this.camera,
    required this.cameraStatus,
    required this.hasForeignCode,
    required this.onSubmitLink,
    required this.onOpenSettings,
    required this.onRetryCamera,
    super.key,
  });

  /// Stays in the tree in every state, because it holds the camera.
  final Widget camera;
  final InvitationCameraStatus cameraStatus;

  /// Whether the camera has seen a QR code that is no invitation.
  final bool hasForeignCode;

  /// Returns whether the text is an invitation link.
  final bool Function(String link) onSubmitLink;
  final VoidCallback onOpenSettings;
  final VoidCallback onRetryCamera;

  @override
  Widget build(BuildContext context) {
    final translations = context.t.shoppingList.sharing.scan;
    final linkController = useTextEditingController();
    final hasLink = useListenableSelector(
      linkController,
      () => linkController.text.trim().isNotEmpty,
    );
    final isLinkInvalid = useState(false);
    void submit() => isLinkInvalid.value = !onSubmitLink(linkController.text);

    final isCameraUsable =
        cameraStatus == InvitationCameraStatus.starting ||
        cameraStatus == InvitationCameraStatus.running;
    return BottomSheetFrame(
      title: context.t.shoppingList.sharing.join.title,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.space16,
        children: [
          Offstage(
            offstage: !isCameraUsable,
            child: _CameraImage(
              camera: camera,
              isStarting: cameraStatus == InvitationCameraStatus.starting,
              hint: hasForeignCode
                  ? translations.invalidLink
                  : translations.hint,
            ),
          ),
          if (!isCameraUsable)
            _CameraNotice(
              status: cameraStatus,
              onOpenSettings: onOpenSettings,
              onRetry: onRetryCamera,
            ),
          LabeledTextField(
            label: translations.linkLabel,
            controller: linkController,
            keyboardType: TextInputType.url,
            textCapitalization: TextCapitalization.none,
            hasSuggestions: false,
            textInputAction: TextInputAction.done,
            errorText: isLinkInvalid.value ? translations.invalidLink : null,
            onChanged: (_) => isLinkInvalid.value = false,
            onSubmitted: (_) {
              if (hasLink) {
                submit();
              }
            },
          ),
          FilledButtonTheme(
            data: buildCompactFilledButtonTheme(context),
            child: FilledButton(
              onPressed: hasLink ? submit : null,
              child: Text(translations.proceed),
            ),
          ),
        ],
      ),
    );
  }
}

class _CameraImage extends StatelessWidget {
  const _CameraImage({
    required this.camera,
    required this.isStarting,
    required this.hint,
  });

  final Widget camera;
  final bool isStarting;
  final String hint;

  @override
  Widget build(BuildContext context) => Column(
    spacing: AppSpacing.space12,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maximumCameraSize),
        child: AspectRatio(
          aspectRatio: 1,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppRadius.large),
            child: ColoredBox(
              color: context.colors.background,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  camera,
                  if (isStarting)
                    const Center(child: CircularProgressIndicator()),
                ],
              ),
            ),
          ),
        ),
      ),
      Semantics(
        liveRegion: true,
        child: Text(
          hint,
          textAlign: TextAlign.center,
          style: TextTheme.of(context).bodyMedium
              ?.copyWith(color: context.colors.inkSecondary),
        ),
      ),
    ],
  );
}

class _CameraNotice extends StatelessWidget {
  const _CameraNotice({
    required this.status,
    required this.onOpenSettings,
    required this.onRetry,
  });

  final InvitationCameraStatus status;
  final VoidCallback onOpenSettings;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final sharing = context.t.shoppingList.sharing;
    final (:title, :hint, :actionLabel, :onAction) = switch (status) {
      InvitationCameraStatus.permissionDenied => (
        title: sharing.scan.permissionDenied.title,
        hint: sharing.scan.permissionDenied.hint,
        actionLabel: sharing.scan.permissionDenied.openSettings,
        onAction: onOpenSettings,
      ),
      InvitationCameraStatus.unavailable => (
        title: sharing.scan.unavailable.title,
        hint: sharing.scan.unavailable.hint,
        actionLabel: null,
        onAction: null,
      ),
      _ => (
        title: sharing.scan.failed.title,
        hint: sharing.scan.failed.hint,
        actionLabel: sharing.join.retry,
        onAction: onRetry,
      ),
    };
    return InlineNotice(
      tone: InlineNoticeTone.info,
      icon: Symbols.no_photography_rounded,
      title: title,
      message: hint,
      isLiveRegion: true,
      actionLabel: actionLabel,
      onAction: onAction,
    );
  }
}
