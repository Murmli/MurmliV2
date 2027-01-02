import 'package:app/app/features/settings/models/subscription_deletion_notice_kind.dart';
import 'package:app/app/features/settings/views/subscription_deletion_notice_view.dart';
import 'package:app/app/ui_kit/components/dialogs/confirmation/async_confirmation_dialog.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/previews/dialog_preview.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _preview(
  SubscriptionDeletionNoticeKind kind, {
  bool isChecking = false,
}) {
  SubscriptionDeletionNoticeView view(VoidCallback onCancel) =>
      SubscriptionDeletionNoticeView(
        kind: kind,
        isChecking: isChecking,
        onManage: () {},
        onContinue: () {},
        onCancel: onCancel,
      );
  return DialogPreview(
    dialog: view(() {}),
    open: (context) => showAsyncConfirmationDialog(
      context,
      builder: (_, close) => view(close),
    ),
  );
}

@widgetbook.UseCase(
  name: 'App Store on this device',
  type: SubscriptionDeletionNoticeView,
  path: '[Features]/Settings',
)
Widget appStoreOnThisDeviceSubscriptionDeletionNoticeView(
  BuildContext context,
) => _preview(SubscriptionDeletionNoticeKind.appStoreOnThisDevice);

@widgetbook.UseCase(
  name: 'App Store elsewhere',
  type: SubscriptionDeletionNoticeView,
  path: '[Features]/Settings',
)
Widget appStoreElsewhereSubscriptionDeletionNoticeView(BuildContext context) =>
    _preview(SubscriptionDeletionNoticeKind.appStoreElsewhere);

@widgetbook.UseCase(
  name: 'Google Play on this device',
  type: SubscriptionDeletionNoticeView,
  path: '[Features]/Settings',
)
Widget googlePlayOnThisDeviceSubscriptionDeletionNoticeView(
  BuildContext context,
) => _preview(SubscriptionDeletionNoticeKind.googlePlayOnThisDevice);

@widgetbook.UseCase(
  name: 'Google Play elsewhere',
  type: SubscriptionDeletionNoticeView,
  path: '[Features]/Settings',
)
Widget googlePlayElsewhereSubscriptionDeletionNoticeView(
  BuildContext context,
) => _preview(SubscriptionDeletionNoticeKind.googlePlayElsewhere);

@widgetbook.UseCase(
  name: 'Both, App Store on this device',
  type: SubscriptionDeletionNoticeView,
  path: '[Features]/Settings',
)
Widget bothWithAppStoreOnThisDeviceSubscriptionDeletionNoticeView(
  BuildContext context,
) => _preview(SubscriptionDeletionNoticeKind.bothWithAppStoreOnThisDevice);

@widgetbook.UseCase(
  name: 'Both, Google Play on this device',
  type: SubscriptionDeletionNoticeView,
  path: '[Features]/Settings',
)
Widget bothWithGooglePlayOnThisDeviceSubscriptionDeletionNoticeView(
  BuildContext context,
) => _preview(SubscriptionDeletionNoticeKind.bothWithGooglePlayOnThisDevice);

@widgetbook.UseCase(
  name: 'Undetermined',
  type: SubscriptionDeletionNoticeView,
  path: '[Features]/Settings',
)
Widget undeterminedSubscriptionDeletionNoticeView(BuildContext context) =>
    _preview(SubscriptionDeletionNoticeKind.undetermined);

@widgetbook.UseCase(
  name: 'Checking',
  type: SubscriptionDeletionNoticeView,
  path: '[Features]/Settings',
)
Widget checkingSubscriptionDeletionNoticeView(BuildContext context) => _preview(
  SubscriptionDeletionNoticeKind.appStoreOnThisDevice,
  isChecking: true,
);
