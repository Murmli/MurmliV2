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

bool isQuantityInputIncomplete(String text) {
  final trimmed = text.trim();
  if (trimmed.isEmpty || !_plainNumberPattern.hasMatch(trimmed)) {
    return false;
  }
  final parts = trimmed.split(RegExp('[.,]'));
  final decimals = parts.length > 1 ? parts.last.length : 0;
  final quantity = double.tryParse(trimmed.replaceAll(',', '.')) ?? 0;
  return quantity == 0 && decimals < 3;
}

double? parseQuantityInput(String text) {
  final trimmed = text.trim();
  return trimmed.isEmpty ? null : double.parse(trimmed.replaceAll(',', '.'));
}
