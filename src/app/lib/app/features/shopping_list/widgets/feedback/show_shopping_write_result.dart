import 'package:material_ui/material_ui.dart';

import '../../../../../i18n/strings.g.dart';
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
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
