import 'dart:convert';

import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/features/settings/app_language.dart';
import 'package:app/app/features/settings/sync/account_settings_data_type.dart';
import 'package:app/app/features/shopping_list/models/categories/market_category.dart';
import 'package:app/app/features/shopping_list/models/items/new_shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item.dart';
import 'package:app/app/features/shopping_list/models/items/shopping_item_edit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../checks/expected_rows.dart';
import '../device/device_snapshot.dart';
import '../notes/note_data_type.dart';
import '../notes/note_row.dart';

/// What the deletion of an item means for the AI of the server:
/// [isRefinedByServer] while the server may still refine the item because it is
/// raw and may be open there, [staysRaw] if an undo has to create it anew as a
/// raw one.
typedef ItemRawness = ({bool isRefinedByServer, bool staysRaw});

/// Compares the local database with what an action of the user should have
/// written. Without this, an action the app silently drops would go unnoticed,
/// because neither the database nor the queue shows a trace of it.
class ActionEffects {
  ActionEffects(this._database, {required this.deviceName});

  final AppDatabase _database;
  final String deviceName;

  Future<void> expectListName(String listId, String name) async => expect(
    [
      for (final list in await _database.select(_database.shoppingLists).get())
        if (list.id == listId) list.name,
    ],
    [name],
    reason: '$deviceName: the name of list $listId after writing it',
  );

  Future<void> expectListDeleted(String listId) async => expect(
    [
      for (final list in await _database.select(_database.shoppingLists).get())
        list.id,
    ],
    isNot(contains(listId)),
    reason: '$deviceName: the lists after deleting $listId',
  );

  Future<void> expectItemsAdded(
    List<NewShoppingItem> items, {
    required String listId,
    required Set<String> previousItemIds,
  }) async => expect(
    await _readNewItems(knownItemIds: previousItemIds),
    unorderedEquals([
      for (final item in items)
        (
          listId: listId,
          name: item.name,
          quantity: item.quantity,
          unit: item.unit?.key,
          category: item.category.key,
          checked: false,
          aiPending: false,
          freeText: item.isFreeText ? true : null,
        ),
    ]),
    reason: '$deviceName: the new items after adding to list $listId',
  );

  Future<void> expectItemEdited(String itemId, ShoppingItemEdit edit) async =>
      expect(
        [
          for (final row in await _readItems())
            if (row.id == itemId)
              (
                name: row.name,
                quantity: row.quantity,
                unit: row.unit,
                category: row.category,
              ),
        ],
        [
          (
            name: edit.name,
            quantity: edit.quantity,
            unit: edit.unitKey,
            category: edit.category.key,
          ),
        ],
        reason: '$deviceName: the values of item $itemId after editing it',
      );

  Future<void> expectChecked(String itemId, {required bool checked}) async =>
      expect(
        [
          for (final row in await _readItems())
            if (row.id == itemId) row.checked,
        ],
        [checked],
        reason: '$deviceName: the check mark of item $itemId after setting it',
      );

  Future<void> expectItemsDeleted(List<String> itemIds) async => expect(
    [
      for (final row in await _readItems())
        if (itemIds.contains(row.id)) row.id,
    ],
    isEmpty,
    reason: '$deviceName: the items left after deleting $itemIds',
  );

  /// Has to run before the item is deleted.
  Future<ItemRawness> readRawness(String itemId) async {
    final row = await (_database.select(
      _database.shoppingListItems,
    )..where((item) => item.id.equals(itemId))).getSingle();
    final waiting = [
      for (final command in await _readCommandsOf(itemId))
        (kind: command.kind, fields: _fieldsOf(command)),
    ];
    final isRaw =
        row.aiPending ||
        waiting.any(
          (command) =>
              command.kind == 'create' && command.fields['freeText'] == true,
        );
    return (
      isRefinedByServer:
          isRaw &&
          (!row.checked ||
              waiting.any((command) => command.fields.containsKey('checked'))),
      staysRaw:
          isRaw &&
          !waiting.any(
            (command) =>
                command.kind == 'setFields' &&
                command.fields.keys.any(itemContentFields.contains),
          ),
    );
  }

  /// [before] and [after] are what remained of the hold around the deletion with
  /// an undo for [hold]. Both kinds move the end of a running hold, but only a
  /// held deletion starts one. A deletion sent at once ends the hold when it
  /// takes the last held command along.
  void expectDeletionHold(
    String itemId, {
    required bool isHeld,
    required Duration hold,
    required Duration? before,
    required Duration? after,
  }) {
    final movedEnd = before != null && before > hold ? before : hold;
    expect(
      after,
      isHeld ? movedEnd : anyOf([isNull, if (before != null) movedEnd]),
      reason:
          '$deviceName: the hold after deleting item $itemId, which has to be '
          '${isHeld ? 'held' : 'sent at once'}',
    );
  }

  /// Expects each of [deletedItems] back under its old id or created anew,
  /// those of [rawItemIds] as raw ones. The app refuses the whole undo if one of
  /// their lists is gone.
  Future<void> expectDeletionUndone(
    List<ShoppingItem> deletedItems, {
    required Set<String> rawItemIds,
    required Set<String> previousListIds,
    required Set<String> previousItemIds,
  }) async {
    if (!previousListIds.containsAll(deletedItems.map((item) => item.listId))) {
      return;
    }
    final itemIds = {for (final row in await _readItems()) row.id};
    expect(
      await _readNewItems(
        knownItemIds: {
          ...previousItemIds,
          for (final item in deletedItems) item.id,
        },
      ),
      unorderedEquals([
        for (final item in deletedItems)
          if (!itemIds.contains(item.id))
            (
              listId: item.listId,
              name: item.name,
              quantity: item.quantity,
              unit: item.unitKey,
              category: item.category.key,
              checked: item.checked,
              aiPending: false,
              freeText: rawItemIds.contains(item.id) ? true : null,
            ),
      ]),
      reason:
          '$deviceName: the items created anew by undoing a deletion, for '
          'those not back under their old id',
    );
  }

  Future<void> expectCategoryOrder(List<MarketCategory> order) async => expect(
    [
      for (final row
          in await _database.select(_database.shoppingCategoryOrders).get())
        row.categories,
    ],
    [
      [for (final category in order) category.key],
    ],
    reason: '$deviceName: the category order after changing it',
  );

  Future<void> expectCategoryOrderReset() async => expect(
    [
      for (final row
          in await _database.select(_database.shoppingCategoryOrders).get())
        ...row.categories,
    ],
    isEmpty,
    reason: '$deviceName: the category order after resetting it',
  );

  Future<void> expectLanguage(AppLanguage language) async => expect(
    [
      for (final row in await _database.select(_database.accountSettings).get())
        row.language,
    ],
    [language.key],
    reason: '$deviceName: the language of the account after setting it',
  );

  Future<void> expectSendErrorReports(bool sendErrorReports) async => expect(
    [
      for (final row in await _database.select(_database.accountSettings).get())
        row.sendErrorReports,
    ],
    [sendErrorReports],
    reason: '$deviceName: the error reports of the account after setting them',
  );

  Future<void> expectLanguageOnDevice(AppLanguage language) async => expect(
    (await readSettingsOverrides(_database))[accountSettingsLanguageField],
    language.key,
    reason: '$deviceName: the language only this device has after setting it',
  );

  Future<void> expectSendErrorReportsOnDevice(
    bool sendErrorReports,
  ) async => expect(
    (await readSettingsOverrides(
      _database,
    ))[accountSettingsSendErrorReportsField],
    sendErrorReports,
    reason:
        '$deviceName: the error reports only this device has after setting them',
  );

  Future<void> expectNote(
    String noteId, {
    required String title,
    required NoteStyle style,
  }) async => expect(
    [
      for (final note in await readNotes(_database))
        if (note.id == noteId) (title: note.title, style: note.style),
    ],
    [(title: title, style: style)],
    reason: '$deviceName: the values of note $noteId after writing it',
  );

  Future<void> expectNoteDeleted(String noteId) async => expect(
    [for (final note in await readNotes(_database)) note.id],
    isNot(contains(noteId)),
    reason: '$deviceName: the notes after deleting $noteId',
  );

  Future<List<ShoppingListItemRow>> _readItems() =>
      _database.select(_database.shoppingListItems).get();

  Future<List<_NewItemValues>> _readNewItems({
    required Set<String> knownItemIds,
  }) async => [
    for (final row in await _readItems())
      if (!knownItemIds.contains(row.id))
        (
          listId: row.scopeId,
          name: row.name,
          quantity: row.quantity,
          unit: row.unit,
          category: row.category,
          checked: row.checked,
          aiPending: row.aiPending,
          freeText: [
            for (final command in await _readCommandsOf(row.id))
              if (command.kind == 'create') _fieldsOf(command)['freeText'],
          ].singleOrNull,
        ),
  ];

  Future<List<SyncCommand>> _readCommandsOf(String recordId) =>
      (_database.select(
        _database.syncCommands,
      )..where((command) => command.recordId.equals(recordId))).get();
}

Map<String, Object?> _fieldsOf(SyncCommand command) => switch (command.fields) {
  final fields? => jsonDecode(fields) as Map<String, Object?>,
  null => const {},
};

/// The values of the row and the `freeText` its waiting `create` carries.
typedef _NewItemValues = ({
  String listId,
  String name,
  double? quantity,
  String? unit,
  String category,
  bool checked,
  bool aiPending,
  Object? freeText,
});
