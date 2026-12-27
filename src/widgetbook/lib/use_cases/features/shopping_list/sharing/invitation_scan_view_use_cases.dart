import 'package:app/app/features/shopping_list/models/sharing/invitation_camera_status.dart';
import 'package:app/app/features/shopping_list/views/sharing/invitation_scan_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/sheet_preview.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

class _ScanDemo extends StatelessWidget {
  const _ScanDemo(this.cameraStatus, {this.hasForeignCode = false});

  final InvitationCameraStatus cameraStatus;
  final bool hasForeignCode;

  @override
  Widget build(BuildContext context) => SheetPreview(
    builder: (_, _) => InvitationScanView(
      camera: const Placeholder(),
      cameraStatus: cameraStatus,
      hasForeignCode: hasForeignCode,
      onSubmitLink: (_) => false,
      onOpenSettings: () {},
      onRetryCamera: () {},
    ),
  );
}

@widgetbook.UseCase(
  name: 'Starting',
  type: InvitationScanView,
  path: '[Features]/Shopping list/Sharing',
)
Widget startingInvitationScanView(BuildContext context) =>
    const _ScanDemo(InvitationCameraStatus.starting);

@widgetbook.UseCase(
  name: 'Scanning',
  type: InvitationScanView,
  path: '[Features]/Shopping list/Sharing',
)
Widget runningInvitationScanView(BuildContext context) =>
    const _ScanDemo(InvitationCameraStatus.running);

@widgetbook.UseCase(
  name: 'Foreign code',
  type: InvitationScanView,
  path: '[Features]/Shopping list/Sharing',
)
Widget foreignCodeInvitationScanView(BuildContext context) =>
    const _ScanDemo(InvitationCameraStatus.running, hasForeignCode: true);

@widgetbook.UseCase(
  name: 'Camera denied',
  type: InvitationScanView,
  path: '[Features]/Shopping list/Sharing',
)
Widget deniedInvitationScanView(BuildContext context) =>
    const _ScanDemo(InvitationCameraStatus.permissionDenied);

@widgetbook.UseCase(
  name: 'No camera',
  type: InvitationScanView,
  path: '[Features]/Shopping list/Sharing',
)
Widget unavailableInvitationScanView(BuildContext context) =>
    const _ScanDemo(InvitationCameraStatus.unavailable);

@widgetbook.UseCase(
  name: 'Camera failed',
  type: InvitationScanView,
  path: '[Features]/Shopping list/Sharing',
)
Widget failedInvitationScanView(BuildContext context) =>
    const _ScanDemo(InvitationCameraStatus.failed);
