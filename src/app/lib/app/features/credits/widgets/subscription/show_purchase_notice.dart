import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/components/dialogs/message_dialog.dart';
import '../../../../ui_kit/foundations/app_symbols.dart';
import '../../models/subscription/purchase_notice.dart';

void showPurchaseNotice(BuildContext context, PurchaseNotice notice) {
  final texts = context.t.credits.subscription.notices;
  final (title, message) = switch (notice) {
    PurchaseNotice.otherAccount => (
      texts.otherAccount.title,
      texts.otherAccount.message,
    ),
    PurchaseNotice.alreadyPurchased => (
      texts.alreadyPurchased.title,
      texts.alreadyPurchased.message,
    ),
  };
  unawaited(
    showMessageDialog(
      context,
      icon: Symbols.info_rounded,
      title: title,
      message: message,
      confirmLabel: texts.confirm,
    ),
  );
}
