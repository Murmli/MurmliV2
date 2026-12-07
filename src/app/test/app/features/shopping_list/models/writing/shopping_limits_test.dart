import 'package:app/app/features/shopping_list/models/writing/shopping_limits.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('trimName', () {
    test('removes whitespace at both ends and keeps inner spaces', () {
      expect(trimName('  Milch  extra '), 'Milch  extra');
    });
  });

  group('isValidItemName', () {
    test('accepts 256 UTF-16 units and rejects 257', () {
      expect(isValidItemName('a' * 256), isTrue);
      expect(isValidItemName('a' * 257), isFalse);
    });

    test('rejects an empty name and a name that is empty after trimming', () {
      expect(isValidItemName(''), isFalse);
      expect(isValidItemName(trimName('   ')), isFalse);
    });

    test('counts an emoji as two UTF-16 units', () {
      expect(isValidItemName('😀' * 128), isTrue);
      expect(isValidItemName('😀' * 129), isFalse);
    });
  });

  group('isValidListName', () {
    test('accepts 100 UTF-16 units and rejects 101', () {
      expect(isValidListName('a' * 100), isTrue);
      expect(isValidListName('a' * 101), isFalse);
    });

    test('counts an emoji as two UTF-16 units', () {
      expect(isValidListName('😀' * 50), isTrue);
      expect(isValidListName('😀' * 51), isFalse);
    });

    test('rejects an empty name', () {
      expect(isValidListName(''), isFalse);
    });
  });

  group('roundQuantity', () {
    test('rounds to three decimals', () {
      expect(roundQuantity(1.23456), 1.235);
    });

    test('rounds a value below half a thousandth to zero', () {
      expect(roundQuantity(0.0004), 0);
    });

    test('keeps a whole number', () {
      expect(roundQuantity(2), 2);
    });
  });

  group('isValidQuantity', () {
    test('accepts values inside the range with at most three decimals', () {
      expect(isValidQuantity(1.5), isTrue);
      expect(isValidQuantity(0.001), isTrue);
      expect(isValidQuantity(999999.999), isTrue);
    });

    test('rejects zero, negative and too large values', () {
      expect(isValidQuantity(0), isFalse);
      expect(isValidQuantity(-1), isFalse);
      expect(isValidQuantity(1000000), isFalse);
    });

    test('rejects exponent notation and more than three decimals', () {
      expect(isValidQuantity(1e-7), isFalse);
      expect(isValidQuantity(1.2345), isFalse);
    });

    test('rejects values that are not finite', () {
      expect(isValidQuantity(double.nan), isFalse);
      expect(isValidQuantity(double.infinity), isFalse);
    });

    test('rejects a value that rounds to zero', () {
      expect(isValidQuantity(roundQuantity(0.0004)), isFalse);
    });
  });

  group('isValidLanguageCode', () {
    test('accepts two or three lowercase letters', () {
      expect(isValidLanguageCode('de'), isTrue);
      expect(isValidLanguageCode('deu'), isTrue);
    });

    test('rejects uppercase, wrong length, a trailing newline and empty', () {
      expect(isValidLanguageCode('DE'), isFalse);
      expect(isValidLanguageCode('d'), isFalse);
      expect(isValidLanguageCode('deut'), isFalse);
      expect(isValidLanguageCode('de\n'), isFalse);
      expect(isValidLanguageCode(''), isFalse);
    });
  });
}
