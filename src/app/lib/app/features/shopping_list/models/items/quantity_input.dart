import '../writing/shopping_limits.dart';

final _plainNumberPattern = RegExp(r'^[0-9]*[.,]?[0-9]*$');

bool isValidQuantityInput(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty) {
    return true;
  }
  if (!_plainNumberPattern.hasMatch(trimmed)) {
    return false;
  }
  final quantity = double.tryParse(trimmed.replaceAll(',', '.'));
  return quantity != null && isValidQuantity(quantity);
}

double? parseQuantityInput(String text) {
  final trimmed = text.trim();
  return trimmed.isEmpty ? null : double.parse(trimmed.replaceAll(',', '.'));
}
