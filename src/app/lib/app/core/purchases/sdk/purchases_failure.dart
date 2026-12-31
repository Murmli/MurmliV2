/// A failed call of the purchases SDK. Message and details of the SDK can
/// contain account ids and purchase data, so only the name of its code is kept.
class PurchasesFailure implements Exception {
  const PurchasesFailure(this.code);

  final String code;

  @override
  String toString() => 'PurchasesFailure: $code';
}
