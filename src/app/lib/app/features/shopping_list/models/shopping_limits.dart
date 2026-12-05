const maxItemNameLength = 256;
const maxListNameLength = 100;
const maxQuantity = 999999.999;
const maxItemsPerList = 1000;
const maxOwnListsPerAccount = 42;

const _quantityDecimals = 3;

final _languageCodePattern = RegExp(r'^[a-z]{2,3}$');

String trimName(String name) => name.trim();

bool isValidItemName(String trimmedName) =>
    trimmedName.isNotEmpty && trimmedName.length <= maxItemNameLength;

bool isValidListName(String trimmedName) =>
    trimmedName.isNotEmpty && trimmedName.length <= maxListNameLength;

double roundQuantity(double quantity) =>
    double.parse(quantity.toStringAsFixed(_quantityDecimals));

bool isValidQuantity(num quantity) {
  if (!quantity.isFinite || quantity <= 0 || quantity > maxQuantity) {
    return false;
  }
  // Within the allowed range only values with more than three decimals print
  // in exponent form, such as 1e-7.
  final text = quantity.toString();
  final decimalPoint = text.indexOf('.');
  return !text.contains('e') &&
      (decimalPoint == -1 ||
          text.length - decimalPoint - 1 <= _quantityDecimals);
}

bool isValidLanguageCode(String code) => _languageCodePattern.hasMatch(code);
