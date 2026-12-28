import 'dart:async';

import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../core/lifecycle/app_foreground_provider.dart';
import '../../../../core/scanner/qr_code_scanner.dart';
import '../../../../ui_kit/components/sheets/bottom_sheet_frame.dart';
import '../../models/sharing/invitation_camera_status.dart';
import '../../providers/sharing/app_settings_opener_provider.dart';
import '../../providers/sharing/pending_invitation_provider.dart';
import '../../views/sharing/invitation_scan_view.dart';

/// Lets a person scan or paste an invitation link. The invitation is received
/// after the sheet has closed, so the join page never opens above it.
Future<void> openInvitationScanSheet(BuildContext context) async {
  final receiveInvitation = await showAppBottomSheet<VoidCallback>(
    context,
    builder: (_, close) => InvitationScanSheet(close: close),
  );
  receiveInvitation?.call();
}

class InvitationScanSheet extends HookConsumerWidget {
  const InvitationScanSheet({required this.close, super.key});

  final ValueChanged<VoidCallback?> close;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scanner = useMemoized(QrCodeScanner.new);
    final cameraStatus = _statusOf(
      useValueListenable(scanner.startError),
      isRunning: useValueListenable(scanner.controller).isRunning,
    );
    final hasOpenedSettings = useRef(false);
    final hasForeignCode = useState(false);
    useEffect(() {
      if (ref.read(appForegroundProvider)) {
        scanner.start();
      }
      return scanner.dispose;
    }, const []);
    ref.listen(appForegroundProvider, (_, isForeground) {
      if (!isForeground) {
        scanner.stop();
      } else if (hasOpenedSettings.value ||
          scanner.startError.value != MobileScannerErrorCode.permissionDenied) {
        // Without a visit to the settings Android would ask for the denied
        // permission again.
        hasOpenedSettings.value = false;
        scanner.start();
      }
    });

    ref.listen(pendingInvitationProvider, (_, invitation) {
      if (invitation != null) {
        close(null);
      }
    });

    final pendingInvitation = ref.watch(pendingInvitationProvider.notifier);
    bool submitLink(String link) {
      final isInvitation = pendingInvitation.isInvitationLink(link);
      if (isInvitation) {
        close(() => pendingInvitation.receive(link));
      }
      return isInvitation;
    }

    return InvitationScanView(
      camera: MobileScanner(
        controller: scanner.controller,
        placeholderBuilder: (_) => const SizedBox.shrink(),
        errorBuilder: (_, _) => const SizedBox.shrink(),
        onDetect: (capture) {
          final codes = capture.barcodes.map((barcode) => barcode.rawValue);
          if (codes.nonNulls.isNotEmpty && !codes.nonNulls.any(submitLink)) {
            hasForeignCode.value = true;
          }
        },
      ),
      cameraStatus: cameraStatus,
      hasForeignCode: hasForeignCode.value,
      onSubmitLink: submitLink,
      onOpenSettings: () {
        hasOpenedSettings.value = true;
        unawaited(ref.read(appSettingsOpenerProvider)());
      },
      onRetryCamera: scanner.start,
    );
  }
}

InvitationCameraStatus _statusOf(
  MobileScannerErrorCode? startError, {
  required bool isRunning,
}) => switch (startError) {
  null when isRunning => InvitationCameraStatus.running,
  null => InvitationCameraStatus.starting,
  MobileScannerErrorCode.permissionDenied =>
    InvitationCameraStatus.permissionDenied,
  MobileScannerErrorCode.unsupported => InvitationCameraStatus.unavailable,
  _ => InvitationCameraStatus.failed,
};
