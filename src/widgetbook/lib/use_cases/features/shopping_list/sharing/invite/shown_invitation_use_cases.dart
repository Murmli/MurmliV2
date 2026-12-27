import 'package:app/app/features/shopping_list/views/sharing/invite/shown_invitation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_qr_code.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

Widget _shownInvitation({Duration? remaining}) => SingleChildScrollView(
  child: ShownInvitation(
    qrCode: sampleQrCode,
    remaining: remaining,
    fullValidity: const Duration(hours: 1),
    isValidityLoading: true,
    onSendLink: (_) {},
    onExpired: () {},
  ),
);

@widgetbook.UseCase(
  name: 'Default',
  type: ShownInvitation,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget defaultShownInvitation(BuildContext context) => _shownInvitation(
  remaining: Duration(
    minutes: context.knobs.int.slider(
      label: 'Minutes',
      initialValue: 48,
      min: 1,
      max: 60,
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Remaining time is loading',
  type: ShownInvitation,
  path: '[Features]/Shopping list/Sharing/Invite',
)
Widget loadingShownInvitation(BuildContext context) => _shownInvitation();
