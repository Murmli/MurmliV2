import '../device/simulated_device.dart';
import 'random_step.dart';

const _maxLists = 8;

const _itemTexts = [
  '2 liter milch',
  'ein beutel mich',
  '500g hackfleisch',
  'bananen, brot und tomaten',
  'Kaffee',
  'Backpapier',
  'Äpfel vom Markt',
  'Geschenk für Oma',
];

/// The description names lists and items by label, because their ids differ
/// between two runs of a seed.
typedef PlannedAction = ({String description, Future<void> Function() run});

/// Turns random steps into actions of the devices and labels what they create.
class DeviceActions {
  /// Labels by id, in the order of creation.
  final _listLabels = <String, String>{};
  final _itemLabels = <String, String>{};

  /// The server gives every new account a first list.
  Future<void> registerFirstList(SimulatedDevice device) async {
    final database = device.database;
    final list = await database.select(database.shoppingLists).getSingle();
    _registerList(list.id);
  }

  Future<PlannedAction> plan(SimulatedDevice device, RandomStep step) async {
    final database = device.database;
    final localListIds = {
      for (final list in await database.select(database.shoppingLists).get())
        list.id,
    };
    final localItems = {
      for (final item
          in await database.select(database.shoppingListItems).get())
        item.id: item,
    };
    final listIds = _listLabels.keys.where(localListIds.contains).toList();
    final items = [for (final id in _itemLabels.keys) ?localItems[id]];
    final action = pickAction(
      step.action,
      possible: {
        if (_listLabels.length < _maxLists) RandomAction.createList,
        if (listIds.isNotEmpty) RandomAction.addItem,
        if (items.isNotEmpty) RandomAction.setChecked,
        if (device.isOffline) ...{
          RandomAction.attemptRoundOffline,
          RandomAction.comeOnline,
        } else ...{
          RandomAction.synchronize,
          RandomAction.goOffline,
        },
      },
    );
    switch (action) {
      case RandomAction.createList:
        final number = _listLabels.length + 1;
        return (
          description: 'create list $number',
          run: () async =>
              _registerList(await device.createList('List $number')),
        );
      case RandomAction.addItem:
        final listId = pickTarget(step.target, listIds);
        final text = pickTarget(step.content, _itemTexts);
        return (
          description: 'add "$text" to ${_listLabels[listId]}',
          run: () async {
            await device.addItem(listId: listId, text: text);
            await _registerNewItems(device);
          },
        );
      case RandomAction.setChecked:
        final item = pickTarget(step.target, items);
        return (
          description:
              '${item.checked ? 'uncheck' : 'check'} '
              '${_itemLabels[item.id]} (${item.name})',
          run: () => device.setChecked(item.id, checked: !item.checked),
        );
      case RandomAction.synchronize:
        return (description: 'synchronize', run: device.synchronize);
      case RandomAction.attemptRoundOffline:
        return (
          description: 'attempt a round offline',
          run: device.attemptRoundOffline,
        );
      case RandomAction.goOffline:
        return (
          description: 'go offline',
          run: () async => device.isOffline = true,
        );
      case RandomAction.comeOnline:
        return (
          description: 'come back online',
          run: () async => device.isOffline = false,
        );
    }
  }

  void _registerList(String id) =>
      _listLabels[id] = 'list ${_listLabels.length + 1}';

  /// One entry can create several items, whose names differ.
  Future<void> _registerNewItems(SimulatedDevice device) async {
    final database = device.database;
    final newItems = [
      for (final item
          in await database.select(database.shoppingListItems).get())
        if (!_itemLabels.containsKey(item.id)) item,
    ]..sort((first, second) => first.name.compareTo(second.name));
    for (final item in newItems) {
      _itemLabels[item.id] = 'item ${_itemLabels.length + 1}';
    }
  }
}
