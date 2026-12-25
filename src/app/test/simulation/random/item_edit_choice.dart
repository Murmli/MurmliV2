import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/measurement_unit.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_edit.dart';

import 'random_step.dart';

const _names = ['Butter', 'Zwiebeln', 'Reis', 'Käse', 'Vollkornbrot'];

const List<({double? quantity, MeasurementUnit? unit})> _amounts = [
  (quantity: null, unit: null),
  (quantity: 3, unit: null),
  (quantity: 1.5, unit: MeasurementUnit.kilogram),
  (quantity: 250, unit: MeasurementUnit.gram),
  (quantity: 2, unit: MeasurementUnit.package),
];

/// Changes name, amount and category of [item] in one of the seven
/// combinations that change at least one of them.
({ShoppingItemEdit edit, String description}) chooseItemEdit(
  ShoppingItem item,
  int content,
) {
  final combination = content % 7 + 1;
  var rest = content ~/ 7;
  T pickOther<T>(List<T> values, bool Function(T value) isCurrent) {
    final others = [
      for (final value in values)
        if (!isCurrent(value)) value,
    ];
    final picked = pickTarget(rest, others);
    rest ~/= others.length;
    return picked;
  }

  final name = combination & 1 == 0
      ? null
      : pickOther(_names, (name) => name == item.name);
  final amount = combination & 2 == 0
      ? null
      : pickOther(
          _amounts,
          (amount) =>
              amount.quantity == item.quantity &&
              amount.unit?.key == item.unitKey,
        );
  final category = combination & 4 == 0
      ? null
      : pickOther(
          MarketCategory.values,
          (category) => category == item.category,
        );
  return (
    edit: ShoppingItemEdit(
      name: name ?? item.name,
      quantity: amount == null ? item.quantity : amount.quantity,
      unitKey: amount == null ? item.unitKey : amount.unit?.key,
      category: category ?? item.category,
    ),
    description: [
      if (name != null) 'name $name',
      if (amount != null)
        'amount ${amount.quantity ?? 'none'} ${amount.unit?.key ?? 'without unit'}',
      if (category != null) 'category ${category.key}',
    ].join(', '),
  );
}
