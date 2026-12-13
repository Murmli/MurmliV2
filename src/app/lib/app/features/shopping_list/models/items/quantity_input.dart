import 'dart:math';

import '../writing/shopping_limits.dart';
import 'measurement_unit.dart';

final _plainNumberPattern = RegExp(r'^[0-9]*[.,]?[0-9]*$');

const _quantityStep = 1.0;

final _steppedUnitKeys = {
  MeasurementUnit.piece.key,
  MeasurementUnit.package.key,
};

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

bool isZeroQuantityInput(String text) {
  final trimmed = text.trim();
  return _plainNumberPattern.hasMatch(trimmed) &&
      double.tryParse(trimmed.replaceAll(',', '.')) == 0;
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

bool isQuantityStepped(String? unitKey) =>
    unitKey == null || _steppedUnitKeys.contains(unitKey);

double? increasedQuantityInput(String text) {
  if (!isValidQuantityInput(text)) {
    return null;
  }
  final increased = roundQuantity(
    (parseQuantityInput(text) ?? 0) + _quantityStep,
  );
  return isValidQuantity(increased) ? increased : null;
}

/// Never goes below one step, so the field keeps a quantity.
double? decreasedQuantityInput(String text) {
  final quantity = isValidQuantityInput(text) ? parseQuantityInput(text) : null;
  if (quantity == null || quantity <= _quantityStep) {
    return null;
  }
  return max(_quantityStep, roundQuantity(quantity - _quantityStep));
}
