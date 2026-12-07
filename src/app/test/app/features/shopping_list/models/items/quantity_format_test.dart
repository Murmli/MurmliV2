import 'package:app/app/features/shopping_list/models/items/quantity_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatQuantity', () {
    test('uses the given decimal separator', () {
      expect(formatQuantity(1.5, decimalSeparator: ','), '1,5');
      expect(formatQuantity(1.5, decimalSeparator: '.'), '1.5');
    });

    test('shows a whole number without separator or decimals', () {
      expect(formatQuantity(2.0, decimalSeparator: ','), '2');
      expect(formatQuantity(2.0, decimalSeparator: '.'), '2');
    });

    test('drops trailing zeros of the decimals', () {
      expect(formatQuantity(1.500, decimalSeparator: ','), '1,5');
      expect(formatQuantity(10.5, decimalSeparator: ','), '10,5');
    });

    test('keeps up to three decimals', () {
      expect(formatQuantity(0.125, decimalSeparator: ','), '0,125');
      expect(formatQuantity(999999.999, decimalSeparator: ','), '999999,999');
    });

    test('adds no thousands separator and keeps the zeros of whole digits', () {
      expect(formatQuantity(1000, decimalSeparator: ','), '1000');
      expect(formatQuantity(100, decimalSeparator: '.'), '100');
    });

    test('hides floating point noise beyond three decimals', () {
      expect(formatQuantity(0.1 + 0.2, decimalSeparator: ','), '0,3');
    });
  });
}
