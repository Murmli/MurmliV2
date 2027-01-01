import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../device/device_snapshot.dart';
import '../notes/note_data_type.dart';
import '../notes/note_row.dart';
import '../recording/account_access/account_access_history.dart';

extension ListCommand on SyncRequestCommand {
  bool get isListCreation => dataType == shoppingList && kind == 'create';

  bool get isListDeletion => dataType == shoppingList && kind == 'delete';
}

/// Whether the block can be the first list of an account, which the server
/// creates by itself.
bool isFirstList(SyncScopeBlock block) => switch (block.records) {
  [SyncRecord(dataType: shoppingList, :final id, fields: {'name': ''})] =>
    block.kind == shoppingList && id == block.scopeId,
  _ => false,
};

typedef RecordKey = ({String dataType, String recordId});

bool grantsRight(List<SyncScopeBlock> scopes, String field) => scopes
    .expand((scope) => scope.records)
    .any(
      (record) => switch (record.fields) {
        final Map<String, Object?> fields =>
          record.dataType == accountStatus && fields[field] == true,
        _ => false,
      },
    );

/// Names the server in failures of its own writes.
const serverWriter = 'the server write';

const personalKind = 'personal';
const shoppingList = 'shoppingList';
const shoppingListItem = 'shoppingListItem';
const _shoppingCategoryOrder = 'shoppingCategoryOrder';

/// Only the server writes these two, no command names them.
const accountProfile = 'accountProfile';
const accountStatus = 'accountStatus';

const accountSettings = 'accountSettings';
const testNote = 'testNote';

/// The fields that win or lose together, by data type.
const Map<String, List<List<String>>> _fieldGroups = {
  shoppingList: [
    ['name'],
  ],
  shoppingListItem: [
    ['name'],
    ['quantity', 'unit'],
    ['category'],
    ['checked'],
  ],
  _shoppingCategoryOrder: [
    ['categories'],
  ],
  accountSettings: [
    ['language'],
    ['sendErrorReports'],
  ],
  testNote: [
    ['title'],
    ['color', 'weight'],
  ],
};

/// Another value in one of them ends the wait of a raw item for the AI of the
/// server.
const itemContentFields = {'name', 'quantity', 'unit', 'category'};

List<List<String>> fieldGroupsOf(String dataType) =>
    _fieldGroups[dataType] ??
    (throw StateError('The checks do not know the data type $dataType'));

/// The fields only a write of the server can name, by data type. No time decides
/// about them: the last write wins.
const Map<String, List<String>> _serverFields = {
  testNote: ['pinned'],
};

Map<String, Object?> serverFieldsIn(SyncRequestCommand command) => {
  for (final field in _serverFields[command.dataType] ?? const <String>[])
    if (command.fields case final fields? when fields.containsKey(field))
      field: fields[field],
};

/// Whether a data type has one record in the personal scope, with its id.
bool isSingleton(String dataType) => switch (dataType) {
  _shoppingCategoryOrder ||
  accountProfile ||
  accountStatus ||
  accountSettings => true,
  _ => false,
};

String tableOf(String dataType) => switch (dataType) {
  shoppingList => $ShoppingListsTable.$name,
  shoppingListItem => $ShoppingListItemsTable.$name,
  _shoppingCategoryOrder => $ShoppingCategoryOrdersTable.$name,
  accountProfile => $AccountProfilesTable.$name,
  accountStatus => $AccountStatusesTable.$name,
  accountSettings => $AccountSettingsTable.$name,
  testNote => notesTable,
  _ => throw StateError('The checks do not know the data type $dataType'),
};

DeviceSnapshot emptySnapshot() => {
  for (final table in [
    $ShoppingListsTable.$name,
    $ShoppingListItemsTable.$name,
    $ShoppingCategoryOrdersTable.$name,
    $AccountProfilesTable.$name,
    $AccountStatusesTable.$name,
    $AccountSettingsTable.$name,
    $SyncScopesTable.$name,
    $SyncMembersTable.$name,
    notesTable,
  ])
    table: {},
};

Map<String, Object?> memberRowOf(
  SyncMemberEntry member, {
  required String scopeId,
}) => SyncMember(
  scopeId: scopeId,
  memberId: member.memberId,
  name: member.name,
  role: member.role,
  state: member.state.name,
  isOwn: member.isOwn,
  ownershipOffered: member.ownershipOffered,
).toJson();

/// The account status the simulation environment stores for these rights.
Map<String, Object?> accountStatusRowOf(
  AccountAccess access, {
  required String scopeId,
}) => rowOf(
  accountStatus,
  scopeId: scopeId,
  recordId: scopeId,
  fields: {
    'mayWrite': access.mayWrite,
    'mayShare': access.mayShare,
    'mayTakeOverOwnership': access.mayTakeOverOwnership,
    'refundLocked': false,
    'reason': 'test',
  },
  createdAt: 0,
  changedAt: 0,
  changedBy: null,
);

/// The row of a record. A field without a value gets the default of a create.
Map<String, Object?> rowOf(
  String dataType, {
  required String scopeId,
  required String recordId,
  required Map<String, Object?> fields,
  required int createdAt,
  required int changedAt,
  required String? changedBy,
}) => switch (dataType) {
  shoppingList => ShoppingListRow(
    id: recordId,
    name: fields['name']! as String,
  ).toJson(),
  shoppingListItem => ShoppingListItemRow(
    id: recordId,
    scopeId: scopeId,
    name: fields['name']! as String,
    quantity: (fields['quantity'] as num?)?.toDouble(),
    unit: fields['unit'] as String?,
    category: fields['category']! as String,
    checked: fields['checked'] as bool? ?? false,
    aiPending: fields['aiPending'] as bool? ?? false,
    language: fields['language']! as String,
    createdAt: createdAt,
    changedAt: changedAt,
    changedBy: changedBy,
  ).toJson(),
  _shoppingCategoryOrder => ShoppingCategoryOrderRow(
    scopeId: scopeId,
    categories: (fields['categories']! as List<Object?>).cast<String>(),
  ).toJson(),
  accountProfile => AccountProfileRow(
    scopeId: scopeId,
    displayName: fields['displayName']! as String,
    displayNameConfirmed: fields['displayNameConfirmed']! as bool,
  ).toJson(),
  accountStatus => AccountStatusRow(
    scopeId: scopeId,
    mayWrite: fields['mayWrite']! as bool,
    mayShare: fields['mayShare']! as bool,
    mayTakeOverOwnership: fields['mayTakeOverOwnership']! as bool,
    refundLocked: fields['refundLocked']! as bool,
    reason: fields['reason']! as String,
  ).toJson(),
  accountSettings => AccountSettingsRow(
    scopeId: scopeId,
    language: fields['language'] as String?,
    sendErrorReports: fields['sendErrorReports'] as bool?,
  ).toJson(),
  testNote => (
    id: recordId,
    scopeId: scopeId,
    title: fields['title']! as String,
    style: (
      color: fields['color'] as String?,
      weight: (fields['weight'] as num?)?.toDouble(),
    ),
    pinned: fields['pinned'] as bool? ?? false,
  ).toJson(),
  _ => throw StateError('The checks do not know the data type $dataType'),
};
