import 'package:talker/talker.dart';

import 'purchases_failure.dart';

void warnOfPurchasesFailure(
  Talker talker,
  String step,
  PurchasesFailure failure,
) => talker.warning('Purchases $step failed: ${failure.code}');

Future<T> logPurchasesFailure<T>(
  Talker talker,
  String step,
  Future<T> Function() call,
) async {
  try {
    return await call();
  } on PurchasesFailure catch (failure) {
    warnOfPurchasesFailure(talker, step, failure);
    rethrow;
  }
}
