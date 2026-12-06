import 'package:dart_mappable/dart_mappable.dart';

part 'market_category.mapper.dart';

@MappableEnum()
enum MarketCategory {
  vegetables('vegetables'),
  fruits('fruits'),
  bakery('bakery'),
  refrigerated('refrigerated'),
  dairy('dairy'),
  meatAndFish('meatAndFish'),
  grainsAndPasta('grainsAndPasta'),
  cannedGoods('cannedGoods'),
  brothsAndSauces('brothsAndSauces'),
  spices('spices'),
  vinegarAndOils('vinegarAndOils'),
  bakingAndCooking('bakingAndCooking'),
  cerealsAndMuesli('cerealsAndMuesli'),
  nuts('nuts'),
  snacks('snacks'),
  sweets('sweets'),
  beverages('beverages'),
  householdGoods('householdGoods'),
  personalCare('personalCare'),
  petFood('petFood'),
  frozen('frozen'),
  miscellaneous('miscellaneous');

  const MarketCategory(this.key);

  final String key;

  static final _byKey = {for (final category in values) category.key: category};

  static MarketCategory? fromKey(String key) => _byKey[key];
}
