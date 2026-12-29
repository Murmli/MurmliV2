import 'dart:math';

import '../writing/shopping_limits.dart';
import 'measurement_unit.dart';

final _plainNumberPattern = RegExp(r'^[0-9]*[.]?[0-9]*$');

const _quantityStep = 1.0;

final _steppedUnitKeys = {
  MeasurementUnit.piece.key,
  MeasurementUnit.package.key,
};

String _normalized(String text) => text.trim().replaceAll(',', '.');

bool isValidQuantityInput(String text) {
  final normalized = _normalized(text);
  if (normalized.isEmpty) {
    return true;
  }
  if (!_plainNumberPattern.hasMatch(normalized)) {
    return false;
  }
  final quantity = double.tryParse(normalized);
  return quantity != null && isValidQuantity(quantity);
}

bool isZeroQuantityInput(String text) {
  final normalized = _normalized(text);
  return _plainNumberPattern.hasMatch(normalized) &&
      double.tryParse(normalized) == 0;
}

bool isQuantityInputIncomplete(String text) {
  final normalized = _normalized(text);
  if (normalized.isEmpty || !_plainNumberPattern.hasMatch(normalized)) {
    return false;
  }
  final parts = normalized.split('.');
  final decimals = parts.length > 1 ? parts.last.length : 0;
  final quantity = double.tryParse(normalized) ?? 0;
  return quantity == 0 && decimals < 3;
}

double? parseQuantityInput(String text) {
  final normalized = _normalized(text);
  return normalized.isEmpty ? null : double.parse(normalized);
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
