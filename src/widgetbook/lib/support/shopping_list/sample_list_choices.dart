import 'package:app/app/features/shopping_list/models/lists/shopping_list_choices.dart';
import 'package:app/app/features/shopping_list/models/lists/shopping_list_summary.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_limits.dart';

const _longNameLength = 100;

const _baseNames = [
  'Wocheneinkauf',
  'Grillabend bei Anna',
  'Wochenmarkt',
  'Picknick am See',
  'Geburtstagsfeier',
  'Drogerie',
  'Bäckerei',
  'Gartenfest',
  'Frühstücksbüfett',
  'Camping am Wochenende',
  'Backen für Weihnachten',
  'Vorräte',
  'Suppenabend',
  'Kuchenbüfett',
  'Raclette zu Silvester',
  'Haushaltsbedarf',
  'Salatbar',
  'Lieblingsrezepte',
  'Spieleabend',
  'Ostereier färben',
  'Besuch am Sonntag',
  'Hofladen',
  'Pizzaabend',
  'Reiseproviant',
  'Smoothies',
  'Brunch mit Freunden',
  'Kräuterbeet',
  'Tierfutter',
  'Mittagessen im Büro',
  'Nachbarschaftsfest',
  'Grundnahrungsmittel',
  'Fondueabend',
  'Marmelade einkochen',
  'Kindergeburtstag',
  'Herbstmarkt',
  'Wanderausflug',
  'Teezeit',
  'Gemüsekiste',
  'Abendbrot',
  'Wintervorrat',
  'Italienische Küche',
  'Dessertbüfett',
];

String _longName(String seed) =>
    List.filled(_longNameLength, seed).join(' ').substring(0, _longNameLength);

int _openItemCount(int index) => switch (index % 5) {
  0 || 4 => 0,
  1 => 1,
  _ => index % 9 + 2,
};

int _itemCount(int index) => index % 5 == 4 ? 0 : _openItemCount(index) + 2;

List<ShoppingListSummary> _summaries(List<String> names) => [
  for (final (index, name) in names.indexed)
    ShoppingListSummary(
      id: 'sample-list-$index',
      name: name,
      openItemCount: _openItemCount(index),
      itemCount: _itemCount(index),
      isOwned: true,
      isShared: false,
    ),
];

List<ShoppingListSummary> fiveSampleLists() => [
  const ShoppingListSummary(
    id: 'sample-list-grill',
    name: 'Grillabend bei Anna',
    openItemCount: 7,
    itemCount: 9,
    isOwned: true,
    isShared: false,
  ),
  const ShoppingListSummary(
    id: 'sample-list-market',
    name: 'Wochenmarkt',
    openItemCount: 0,
    itemCount: 5,
    isOwned: true,
    isShared: false,
  ),
  const ShoppingListSummary(
    id: 'sample-list-picnic',
    name: 'Picknick am See',
    openItemCount: 1,
    itemCount: 4,
    isOwned: false,
    isShared: true,
  ),
  const ShoppingListSummary(
    id: 'sample-list-weekly',
    name: 'Wocheneinkauf',
    openItemCount: 12,
    itemCount: 12,
    isOwned: true,
    isShared: false,
  ),
  const ShoppingListSummary(
    id: 'sample-list-unnamed',
    name: '',
    openItemCount: 0,
    itemCount: 0,
    isOwned: true,
    isShared: false,
  ),
];

List<ShoppingListSummary> limitSampleLists() =>
    _summaries(_baseNames.take(maxOwnListsPerAccount).toList());

List<ShoppingListSummary> manySampleLists() {
  final names = _baseNames.take(maxOwnListsPerAccount).toList();
  names[3] = '';
  names[10] = _longName('Wocheneinkauf');
  names[20] = _longName('Gartenfest');
  return _summaries(names);
}

ShoppingListChoices sampleListChoices(
  List<ShoppingListSummary> lists, {
  int? openedIndex = 0,
}) => buildShoppingListChoices(
  lists,
  openedIndex == null ? null : lists[openedIndex].id,
);
