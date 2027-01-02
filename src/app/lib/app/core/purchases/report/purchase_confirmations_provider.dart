import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'purchase_confirmations_provider.g.dart';

/// Counts the purchases the backend has confirmed since the app start, so
/// that listeners learn of every one. Only `PurchaseReporter` calls [add].
@Riverpod(keepAlive: true)
class PurchaseConfirmations extends _$PurchaseConfirmations {
  @override
  int build() => 0;

  void add() => state++;
}
