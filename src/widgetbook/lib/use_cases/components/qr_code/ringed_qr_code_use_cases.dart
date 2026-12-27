import 'package:app/app/ui_kit/components/qr_code/ringed_qr_code.dart';
import 'package:app/i18n/strings.g.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_qr_code.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

@widgetbook.UseCase(
  name: 'With a ring',
  type: RingedQrCode,
  path: '[Components]/Qr code',
)
Widget withRingRingedQrCode(BuildContext context) => Center(
  child: RingedQrCode(
    matrix: sampleQrCode,
    semanticLabel: context.t.shoppingList.sharing.invite.qrCode,
    remainingFraction: context.knobs.double.slider(
      label: 'Remaining',
      initialValue: 0.7,
      min: 0,
      max: 1,
    ),
  ),
);

@widgetbook.UseCase(
  name: 'Without a ring',
  type: RingedQrCode,
  path: '[Components]/Qr code',
)
Widget withoutRingRingedQrCode(BuildContext context) => Center(
  child: RingedQrCode(
    matrix: sampleQrCode,
    semanticLabel: context.t.shoppingList.sharing.invite.qrCode,
  ),
);
