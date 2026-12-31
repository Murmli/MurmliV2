import 'package:talker/talker.dart';

import 'purchases_failure.dart';

Future<T> logPurchasesFailure<T>(
  Talker talker,
  String step,
  Future<T> Function() call,
) async {
  try {
    return await call();
  } on PurchasesFailure catch (failure) {
    talker.warning('Purchases $step failed: ${failure.code}');
    rethrow;
  }
}
