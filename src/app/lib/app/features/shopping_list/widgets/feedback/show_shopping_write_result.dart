import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
import '../../../../ui_kit/foundations/app_haptics.dart';
import '../../models/writing/shopping_write_result.dart';
import '../../views/feedback/shopping_write_message.dart';

void showShoppingWriteResult(
  ScaffoldMessengerState messenger,
  Translations translations,
  ShoppingWriteResult result,
) {
  final message = shoppingWriteMessage(translations, result);
  if (message == null) {
    return;
  }
  unawaited(AppHaptics.error());
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// Call it before the first await; the returned function works after
/// [context] is gone.
void Function(ShoppingWriteResult result) shoppingWriteReporter(
  BuildContext context,
) {
  final messenger = ScaffoldMessenger.of(context);
  final translations = context.t;
  return (result) => showShoppingWriteResult(messenger, translations, result);
}
