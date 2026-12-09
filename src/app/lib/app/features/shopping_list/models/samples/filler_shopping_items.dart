import '../../../../../i18n/strings.g.dart';
import '../categories/market_category.dart';
import '../items/measurement_unit.dart';
import '../items/new_shopping_item.dart';

const _quantifiedEvery = 4;
const _checkedEvery = 20;
const _quantityCycle = 9;

List<({NewShoppingItem item, bool checked})> fillerShoppingItems(
  Translations translations, {
  required int startNumber,
  required int count,
}) => [
  for (var index = 0; index < count; index++)
    (
      item: NewShoppingItem(
        name: translations.shoppingList.samples.fillerItem(
          number: startNumber + index,
        ),
        category: MarketCategory.values[index % MarketCategory.values.length],
        quantity: index % _quantifiedEvery == 0
            ? (index % _quantityCycle + 1).toDouble()
            : null,
        unit: index % _quantifiedEvery == 0 ? MeasurementUnit.piece : null,
      ),
      checked: index % _checkedEvery == 0,
    ),
];
