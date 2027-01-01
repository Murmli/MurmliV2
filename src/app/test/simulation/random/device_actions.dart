import 'package:app/app/core/sync/data_types/sync_command_kind.dart';
import 'package:app/app/features/settings/app_language.dart';
import 'package:app/app/features/shopping_list/data/items/shopping_item_mapping.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/writing/shopping_write_holds.dart';
import 'package:app/app/features/shopping_list/sync/shopping_list_item_data_type.dart';
import 'package:drift/drift.dart';
import 'package:flutter_test/flutter_test.dart';

import '../device/simulated_device.dart';
import '../environment/network_fault.dart';
import '../environment/simulation_bootstrap.dart';
import '../notes/device_notes.dart';
import '../notes/note_data_type.dart';
import '../notes/note_labels.dart';
import '../notes/note_row.dart';
import '../notes/note_style_choice.dart';
import 'action_effects.dart';
import 'item_edit_choice.dart';
import 'random_step.dart';
import 'server_restore/seen_records.dart';
import 'sharing/local_list.dart';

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

/// The description names lists, items and notes by label, because their ids
/// differ between two runs of a seed. The run returns the fault that took effect.
/// The fault is null for an action without a round.
typedef PlannedAction = ({
  RandomAction kind,
  String description,
  NetworkFault? fault,
  Future<NetworkFault?> Function() run,
});

/// Turns random steps into actions of the devices of all users and labels what
/// they create.
class DeviceActions {
  DeviceActions(this._simulation);

  final SimulationBootstrap _simulation;

  /// Numbers by id, in the order of creation.
  final _listNumbers = <String, int>{};

  /// Also counts a list whose creation is still running on another device.
  var _listCount = 0;

  /// Labels by id, in the order of creation.
  final _itemLabels = <String, String>{};
  var _renameCount = 0;

  /// By device, the deleted items an undo has to create anew as raw ones.
  final _rawDeletedItemIds = <String, Set<String>>{};

  final noteLabels = NoteLabels();
  var _noteTitleChangeCount = 0;

  late final _seenLists = SeenRecords(_simulation.book);
  late final _seenNotes = SeenRecords(_simulation.book);

  void noteServerSnapshot() {
    _seenLists.noteServerSnapshot();
    _seenNotes.noteServerSnapshot();
  }

  void noteServerRestore() {
    _seenLists.noteServerRestore();
    _seenNotes.noteServerRestore();
  }

  /// The server gives every new account a first list. The [device] has to be the
  /// first one that synced the account.
  Future<void> registerFirstList(SimulatedDevice device) async {
    final database = device.database;
    final list = await database.select(database.shoppingLists).getSingle();
    _listNumbers[list.id] = ++_listCount;
  }

  Future<PlannedAction> plan(
    SimulatedDevice device,
    RandomStep step,
    DrawnFault? fault,
  ) async {
    final undo = device.undo..forgetExpired();
    final database = device.database;
    final effects = _effectsOn(device);
    final localListIds = {
      for (final list in await database.select(database.shoppingLists).get())
        list.id,
    };
    final localItems = {
      for (final row in await database.select(database.shoppingListItems).get())
        row.id: shoppingItemOf(row, null),
    };
    final listIds = this.listIds.where(localListIds.contains).toList();
    final ownedListIds = [
      for (final list in await describeLocalLists(
        database,
        localListIds: listIds,
      ))
        if (list.isOwned) list.listId,
    ];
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
    final localNotes = {
      for (final note in await readNotes(database)) note.id: note,
    };
    final notes = [for (final id in noteLabels.noteIds) ?localNotes[id]];
    final kind = pickAction(
      step.action,
      possible: possibleActions((
        isSignedIn: device.account != null,
        isOffline: device.isOffline,
        listCount: localListIds.length,
        possibleListCount: _seenLists.countWith(device.name, localListIds),
        hasOwnedList: ownedListIds.isNotEmpty,
        hasItem: items.isNotEmpty,
        hasUncheckedItem: uncheckedItems.isNotEmpty,
        hasCheckedItem: checkedItems.isNotEmpty,
        isUndoOffered: deletedItems.isNotEmpty,
        isTakeBackOffered: heldItems.isNotEmpty,
        hasNote: notes.isNotEmpty,
        possibleNoteCount: _seenNotes.countWith(
          device.name,
          await readPossibleNoteIds(database),
        ),
      )),
    );
    PlannedAction planned(String description, Future<void> Function() run) => (
      kind: kind,
      description: description,
      fault: null,
      run: () async {
        await run();
        return null;
      },
    );
    PlannedAction plannedRound(
      String description,
      Future<NetworkFault?> Function() run,
    ) => (kind: kind, description: description, fault: fault?.fault, run: run);

    switch (kind) {
      case RandomAction.createList:
        final number = ++_listCount;
        return planned(
          'create list $number',
          () => _createList(device, number),
        );
      case RandomAction.openList:
        final listId = pickTarget(step.target, listIds);
        return planned(
          'open ${listLabel(listId)}',
          () => device.openList(listId),
        );
      case RandomAction.renameList:
        final listId = pickTarget(step.target, listIds);
        final name = _nextNameOf(listId);
        return planned(
          'rename ${listLabel(listId)} to "$name"',
          () => _renameList(device, listId, name),
        );
      case RandomAction.deleteList:
        final listId = pickTarget(step.target, ownedListIds);
        return planned('delete ${listLabel(listId)}', () async {
          await device.deleteList(listId);
          await effects.expectListDeleted(listId);
        });
      case RandomAction.addItem:
        final listId = pickTarget(step.target, listIds);
        final text = pickTarget(step.content, _itemTexts);
        return planned(
          'add "$text" to ${listLabel(listId)}',
          () => _addItem(device, listId, text),
        );
      case RandomAction.editItem:
        final item = pickTarget(step.target, items);
        final (:edit, :description) = chooseItemEdit(item, step.content);
        return planned('edit ${_describe([item])}: $description', () async {
          if (await device.editItem(item, edit)) {
            await effects.expectItemEdited(item.id, edit);
          }
        });
      case RandomAction.setChecked:
        final item = pickTarget(step.target, items);
        return planned(
          '${item.checked ? 'uncheck' : 'check'} ${_describe([item])}',
          () async {
            undo.forgetCheck(item.id);
            if (await device.setChecked(item.id, checked: !item.checked)) {
              await effects.expectChecked(item.id, checked: !item.checked);
            }
          },
        );
      case RandomAction.checkHeld:
        final item = pickTarget(step.target, uncheckedItems);
        return planned('check ${_describe([item])}, held', () async {
          if (await undo.checkHeld(item.id)) {
            await effects.expectChecked(item.id, checked: true);
          }
        });
      case RandomAction.takeBackCheck:
        final item = pickTarget(step.target, heldItems);
        return planned('take back the check of ${_describe([item])}', () async {
          if (await undo.takeBackCheck(item.id)) {
            await effects.expectChecked(item.id, checked: false);
          }
        });
      case RandomAction.deleteItem:
        final item = pickTarget(step.target, items);
        return planned('delete ${_describe([item])}', () async {
          if (await device.deleteItems([item.id])) {
            await effects.expectItemsDeleted([item.id]);
          }
        });
      case RandomAction.deleteItemHeld:
        final item = pickTarget(step.target, items);
        final offer = _undoOffer(step);
        return planned(
          'delete ${_describe([item])}, undo for ${offer.inSeconds} s',
          () async {
            final rawness = await _noteRawness(device, item.id);
            final previousHold = undo.remainingHold;
            if (!await undo.deleteItem(item.id, offer: offer)) {
              return;
            }
            effects.expectDeletionHold(
              item.id,
              isHeld: !rawness.isRefinedByServer,
              hold: deletionCommandHold(offer),
              before: previousHold,
              after: undo.remainingHold,
            );
            await effects.expectItemsDeleted([item.id]);
          },
        );
      case RandomAction.deleteCheckedItems:
        final targets = _itemsOfOneList(step.target, checkedItems);
        final targetIds = [for (final item in targets) item.id];
        final offer = _undoOffer(step);
        return planned('delete the checked ${_describe(targets)}, '
            'undo for ${offer.inSeconds} s', () async {
          for (final itemId in targetIds) {
            await _noteRawness(device, itemId);
          }
          if (await undo.deleteCheckedItems(targetIds, offer: offer)) {
            await effects.expectItemsDeleted(targetIds);
          }
        });
      case RandomAction.clearList:
        final targets = _itemsOfOneList(step.target, items);
        final targetIds = [for (final item in targets) item.id];
        return planned('clear ${listLabel(targets.first.listId)} of '
            '${_describe(targets)}', () async {
          if (await device.deleteItems(targetIds)) {
            await effects.expectItemsDeleted(targetIds);
          }
        });
      case RandomAction.undoDeletion:
        return planned(
          'undo the deletion of ${_describe(deletedItems)}',
          () async {
            if (!await undo.undoDeletions()) {
              return;
            }
            await _registerNewItems(device);
            await effects.expectDeletionUndone(
              deletedItems,
              rawItemIds: _rawDeletedItemIds[device.name] ?? const {},
              previousListIds: localListIds,
              previousItemIds: localItems.keys.toSet(),
            );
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
          () async {
            if (await device.changeCategoryOrder(order)) {
              await effects.expectCategoryOrder(order);
            }
          },
        );
      case RandomAction.resetCategoryOrder:
        return planned('reset the category order', () async {
          if (await device.resetCategoryOrder()) {
            await effects.expectCategoryOrderReset();
          }
        });
      case RandomAction.setLanguage:
        final language = pickTarget(step.content, AppLanguage.values);
        return planned('set the language to ${language.key}', () async {
          if (await device.setLanguage(language)) {
            await effects.expectLanguage(language);
          } else {
            await effects.expectLanguageOnDevice(language);
          }
        });
      case RandomAction.setSendErrorReports:
        final sendErrorReports = step.content.isEven;
        return planned(
          'switch error reports ${sendErrorReports ? 'on' : 'off'}',
          () async {
            if (await device.setSendErrorReports(sendErrorReports)) {
              await effects.expectSendErrorReports(sendErrorReports);
            } else {
              await effects.expectSendErrorReportsOnDevice(sendErrorReports);
            }
          },
        );
      case RandomAction.createNote:
        final number = noteLabels.takeNumber();
        final title = 'Note $number';
        final choice = step.content.isEven
            ? null
            : chooseNoteStyle(plainNoteStyle, step.content ~/ 2);
        return planned(
          'create note $number${choice == null ? '' : ': ${choice.description}'}',
          () async {
            final noteId = await device.notes.create(
              title,
              style: choice?.style,
            );
            if (noteId == null) {
              return;
            }
            noteLabels.register(noteId, number);
            await effects.expectNote(
              noteId,
              title: title,
              style: choice?.style ?? plainNoteStyle,
            );
          },
        );
      case RandomAction.changeNoteTitle:
        final note = pickTarget(step.target, notes);
        final title =
            'Note ${noteLabels.numberOf(note.id)} changed ${++_noteTitleChangeCount}';
        return planned(
          'title ${noteLabels.labelOf(note.id)} "$title"',
          () async {
            if (await device.notes.changeTitle(note, title)) {
              await effects.expectNote(
                note.id,
                title: title,
                style: note.style,
              );
            }
          },
        );
      case RandomAction.changeNoteStyle:
        final note = pickTarget(step.target, notes);
        final (:style, :description) = chooseNoteStyle(
          note.style,
          step.content,
        );
        return planned(
          'style ${noteLabels.labelOf(note.id)}: $description',
          () async {
            if (await device.notes.changeStyle(note, style)) {
              await effects.expectNote(
                note.id,
                title: note.title,
                style: style,
              );
            }
          },
        );
      case RandomAction.deleteNote:
        final note = pickTarget(step.target, notes);
        return planned('delete ${noteLabels.labelOf(note.id)}', () async {
          if (await device.notes.delete(note)) {
            await effects.expectNoteDeleted(note.id);
          }
        });
      case RandomAction.synchronize:
        return plannedRound(
          'synchronize',
          () => device.synchronize(fault: fault),
        );
      case RandomAction.requestFullState:
        return plannedRound(
          'request the full state',
          () => device.requestFullState(fault: fault),
        );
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
        return plannedRound(
          'go to the background and come back',
          () => device.sendToBackground(fault: fault),
        );
      case RandomAction.restart:
        return planned('restart', device.restart);
      case RandomAction.signOut:
        return planned('sign out', device.signOut);
      case RandomAction.signIn:
        return plannedRound('sign in', () async {
          await _simulation.signIn(device);
          final effective = await device.synchronize(fault: fault);
          if (effective != null) {
            // Without a first sync the device cannot write.
            await device.synchronize();
          }
          return effective;
        });
    }
  }

  /// Returns the id of the new list. The account has to be allowed to write.
  Future<String> createList(SimulatedDevice device) async =>
      await _createList(device, ++_listCount) ??
      fail('${device.name}: the app refused to create a list');

  Future<void> renameList(SimulatedDevice device, String listId) =>
      _renameList(device, listId, _nextNameOf(listId));

  Future<void> addItem(SimulatedDevice device, String listId) =>
      _addItem(device, listId, _itemTexts.first);

  /// Those of all users, in the order of creation.
  Iterable<String> get listIds => _listNumbers.keys;

  String listLabel(String id) => 'list ${_listNumbers[id]}';

  Future<String?> _createList(SimulatedDevice device, int number) async {
    final name = 'List $number';
    final listId = await device.createListIfAllowed(name);
    if (listId == null) {
      return null;
    }
    _listNumbers[listId] = number;
    await _effectsOn(device).expectListName(listId, name);
    return listId;
  }

  String _nextNameOf(String listId) =>
      'List ${_listNumbers[listId]} renamed ${++_renameCount}';

  Future<void> _renameList(
    SimulatedDevice device,
    String listId,
    String name,
  ) async {
    if (await device.renameList(listId, name)) {
      await _effectsOn(device).expectListName(listId, name);
    }
  }

  /// Has to run before the item is deleted with an undo. It can come back under
  /// its id and be deleted again as a changed one.
  Future<ItemRawness> _noteRawness(
    SimulatedDevice device,
    String itemId,
  ) async {
    final rawItemIds = _rawDeletedItemIds.putIfAbsent(device.name, () => {});
    final rawness = await _effectsOn(device).readRawness(itemId);
    if (rawness.staysRaw) {
      rawItemIds.add(itemId);
    } else {
      rawItemIds.remove(itemId);
    }
    return rawness;
  }

  Future<void> _addItem(
    SimulatedDevice device,
    String listId,
    String text,
  ) async {
    final database = device.database;
    final previousItemIds = {
      for (final row in await database.select(database.shoppingListItems).get())
        row.id,
    };
    if (!await device.addItem(listId: listId, text: text)) {
      return;
    }
    await _registerNewItems(device);
    await _effectsOn(device).expectItemsAdded(
      [
        NewShoppingItem(
          name: text,
          category: MarketCategory.miscellaneous,
          isFreeText: true,
        ),
      ],
      listId: listId,
      previousItemIds: previousItemIds,
    );
  }

  ActionEffects _effectsOn(SimulatedDevice device) =>
      ActionEffects(device.database, deviceName: device.name);

  Duration _undoOffer(RandomStep step) =>
      step.content.isEven ? deletionUndoDuration : longerDeletionUndoDuration;

  List<ShoppingItem> _itemsOfOneList(int value, List<ShoppingItem> items) {
    final listIds = [
      for (final listId in _listNumbers.keys)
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
