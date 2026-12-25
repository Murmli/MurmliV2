import 'package:app/app/core/sync/data_types/sync_command_kind.dart';
import 'package:app/app/features/settings/app_language.dart';
import 'package:app/app/features/shopping_list/data/items/shopping_item_mapping.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_holds.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:drift/drift.dart';

import '../device/simulated_device.dart';
import '../environment/simulation_bootstrap.dart';
import 'item_edit_choice.dart';
import 'random_step.dart';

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
typedef PlannedAction = ({
  RandomAction kind,
  String description,
  Future<void> Function() run,
});

/// Turns random steps into actions of the devices and labels what they create.
class DeviceActions {
  DeviceActions(this._simulation);

  final SimulationBootstrap _simulation;

  /// Labels by id, in the order of creation.
  final _listLabels = <String, String>{};
  final _itemLabels = <String, String>{};
  var _renameCount = 0;

  /// The server gives every new account a first list.
  Future<void> registerFirstList(SimulatedDevice device) async {
    final database = device.database;
    final list = await database.select(database.shoppingLists).getSingle();
    _registerList(list.id);
  }

  Future<PlannedAction> plan(SimulatedDevice device, RandomStep step) async {
    final undo = device.undo..forgetExpired();
    final database = device.database;
    final localListIds = {
      for (final list in await database.select(database.shoppingLists).get())
        list.id,
    };
    final localItems = {
      for (final row in await database.select(database.shoppingListItems).get())
        row.id: shoppingItemOf(row, null),
    };
    final listIds = _listLabels.keys.where(localListIds.contains).toList();
    final items = [for (final id in _itemLabels.keys) ?localItems[id]];
    final heldItemIds = undo.heldItemIds;
    final heldItems = [
      for (final item in items)
        if (heldItemIds.contains(item.id)) item,
    ];
    final uncheckedItems = [
      for (final item in items)
        if (!item.checked && !heldItemIds.contains(item.id)) item,
    ];
    final checkedItems = [
      for (final item in items)
        if (item.checked) item,
    ];
    final deletedItems = undo.deletions.itemsBefore;
    final kind = pickAction(
      step.action,
      possible: possibleActions((
        isSignedIn: device.account != null,
        isOffline: device.isOffline,
        listCount: localListIds.length,
        hasItem: items.isNotEmpty,
        hasUncheckedItem: uncheckedItems.isNotEmpty,
        hasCheckedItem: checkedItems.isNotEmpty,
        isUndoOffered: deletedItems.isNotEmpty,
        isTakeBackOffered: heldItems.isNotEmpty,
      )),
    );
    PlannedAction planned(String description, Future<void> Function() run) =>
        (kind: kind, description: description, run: run);

    switch (kind) {
      case RandomAction.createList:
        final number = _listLabels.length + 1;
        return planned(
          'create list $number',
          () async => _registerList(await device.createList('List $number')),
        );
      case RandomAction.openList:
        final listId = pickTarget(step.target, listIds);
        return planned(
          'open ${_listLabels[listId]}',
          () => device.openList(listId),
        );
      case RandomAction.renameList:
        final listId = pickTarget(step.target, listIds);
        final number = _listLabels.keys.toList().indexOf(listId) + 1;
        final name = 'List $number renamed ${++_renameCount}';
        return planned(
          'rename ${_listLabels[listId]} to "$name"',
          () => device.renameList(listId, name),
        );
      case RandomAction.deleteList:
        final listId = pickTarget(step.target, listIds);
        return planned(
          'delete ${_listLabels[listId]}',
          () => device.deleteList(listId),
        );
      case RandomAction.addItem:
        final listId = pickTarget(step.target, listIds);
        final text = pickTarget(step.content, _itemTexts);
        return planned('add "$text" to ${_listLabels[listId]}', () async {
          await device.addItem(listId: listId, text: text);
          await _registerNewItems(device);
        });
      case RandomAction.editItem:
        final item = pickTarget(step.target, items);
        final (:edit, :description) = chooseItemEdit(item, step.content);
        return planned(
          'edit ${_describe([item])}: $description',
          () => device.editItem(item, edit),
        );
      case RandomAction.setChecked:
        final item = pickTarget(step.target, items);
        return planned(
          '${item.checked ? 'uncheck' : 'check'} ${_describe([item])}',
          () async {
            undo.forgetCheck(item.id);
            await device.setChecked(item.id, checked: !item.checked);
          },
        );
      case RandomAction.checkHeld:
        final item = pickTarget(step.target, uncheckedItems);
        return planned(
          'check ${_describe([item])}, held',
          () => undo.checkHeld(item.id),
        );
      case RandomAction.takeBackCheck:
        final item = pickTarget(step.target, heldItems);
        return planned(
          'take back the check of ${_describe([item])}',
          () => undo.takeBackCheck(item.id),
        );
      case RandomAction.deleteItem:
        final item = pickTarget(step.target, items);
        return planned(
          'delete ${_describe([item])}',
          () => device.deleteItems([item.id]),
        );
      case RandomAction.deleteItemHeld:
        final item = pickTarget(step.target, items);
        final offer = _undoOffer(step);
        return planned(
          'delete ${_describe([item])}, undo for ${offer.inSeconds} s',
          () => undo.deleteItem(item.id, offer: offer),
        );
      case RandomAction.deleteCheckedItems:
        final targets = _itemsOfOneList(step.target, checkedItems);
        final offer = _undoOffer(step);
        return planned(
          'delete the checked ${_describe(targets)}, '
          'undo for ${offer.inSeconds} s',
          () => undo.deleteCheckedItems([
            for (final item in targets) item.id,
          ], offer: offer),
        );
      case RandomAction.clearList:
        final targets = _itemsOfOneList(step.target, items);
        return planned(
          'clear ${_listLabels[targets.first.listId]} of '
          '${_describe(targets)}',
          () => device.deleteItems([for (final item in targets) item.id]),
        );
      case RandomAction.undoDeletion:
        return planned(
          'undo the deletion of ${_describe(deletedItems)}',
          () async {
            await undo.undoDeletions();
            await _registerNewItems(device);
          },
        );
      case RandomAction.changeCategoryOrder:
        final order = [...await device.readCategoryOrder()];
        final from = step.target % order.length;
        final category = order.removeAt(from);
        // Never the position the category had.
        final to =
            (from + 1 + step.content % order.length) % (order.length + 1);
        order.insert(to, category);
        return planned(
          'move category ${category.key} from $from to $to',
          () => device.changeCategoryOrder(order),
        );
      case RandomAction.resetCategoryOrder:
        return planned('reset the category order', device.resetCategoryOrder);
      case RandomAction.setLanguage:
        final language = pickTarget(step.content, AppLanguage.values);
        return planned(
          'set the language to ${language.key}',
          () => device.setLanguage(language),
        );
      case RandomAction.setSendErrorReports:
        final sendErrorReports = step.content.isEven;
        return planned(
          'switch error reports ${sendErrorReports ? 'on' : 'off'}',
          () => device.setSendErrorReports(sendErrorReports),
        );
      case RandomAction.synchronize:
        return planned('synchronize', device.synchronize);
      case RandomAction.requestFullState:
        return planned('request the full state', device.requestFullState);
      case RandomAction.attemptRoundOffline:
        return planned('attempt a round offline', device.attemptRoundOffline);
      case RandomAction.goOffline:
        return planned('go offline', () async => device.isOffline = true);
      case RandomAction.comeOnline:
        return planned(
          'come back online',
          () async => device.isOffline = false,
        );
      case RandomAction.sendToBackground:
        return planned(
          'go to the background and come back',
          device.sendToBackground,
        );
      case RandomAction.restart:
        return planned('restart', device.restart);
      case RandomAction.signOut:
        return planned('sign out', device.signOut);
      case RandomAction.signIn:
        return planned('sign in', () async {
          await _simulation.signIn(device);
          await device.synchronize();
        });
    }
  }

  Duration _undoOffer(RandomStep step) =>
      step.content.isEven ? deletionUndoDuration : longerDeletionUndoDuration;

  List<ShoppingItem> _itemsOfOneList(int value, List<ShoppingItem> items) {
    final listIds = [
      for (final listId in _listLabels.keys)
        if (items.any((item) => item.listId == listId)) listId,
    ];
    final listId = pickTarget(value, listIds);
    return [
      for (final item in items)
        if (item.listId == listId) item,
    ];
  }

  String _describe(List<ShoppingItem> items) =>
      [for (final item in items) '${_itemLabels[item.id]} (${item.name})']
          .join(', ');

  void _registerList(String id) =>
      _listLabels[id] = 'list ${_listLabels.length + 1}';

  /// Names do not tell new items apart, because an undo can create several of
  /// the same name.
  Future<void> _registerNewItems(SimulatedDevice device) async {
    final database = device.database;
    final commands =
        await (database.select(database.syncCommands)
              ..where(
                (command) =>
                    command.kind.equals(SyncCommandKind.create.name) &
                    command.dataType.equals(
                      const ShoppingListItemDataType().name,
                    ),
              )
              ..orderBy([(command) => OrderingTerm.asc(command.sequence)]))
            .get();
    for (final command in commands) {
      _itemLabels.putIfAbsent(
        command.recordId,
        () => 'item ${_itemLabels.length + 1}',
      );
    }
  }
}
