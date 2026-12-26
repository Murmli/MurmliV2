import 'dart:convert';

import '../recording/sync_book.dart';

typedef Json = Map<String, Object?>;

const personalScopeId = 'personal';

/// Writes exchanges into a book the way the simulated network does.
class ExchangeRecorder {
  final book = SyncBook();

  /// Without [results] every command is applied.
  void record({
    String deviceName = 'device a',
    int statusCode = 200,
    List<Json> commands = const [],
    List<Json>? results,
    List<Json> scopes = const [],
    List<Json> removedScopes = const [],
    int serverTime = 1,
    bool isReceived = true,
  }) => book.record(
    deviceName: deviceName,
    request: {
      'dataTypes': [
        'shoppingList',
        'shoppingListItem',
        'shoppingCategoryOrder',
        'accountSettings',
      ],
      'commands': commands,
    },
    statusCode: statusCode,
    responseBody: jsonEncode({
      'results':
          results ??
          [for (final command in commands) resultOf(command, 'applied')],
      'scopes': scopes,
      'removedScopes': removedScopes,
      'coversAllScopes': false,
      'token': 'token',
      'hasMore': false,
      'serverTime': serverTime,
    }),
    isReceived: isReceived,
  );
}

Json resultOf(Json command, String status, {String? reason}) => {
  'commandId': command['id'],
  'status': status,
  'reason': ?reason,
};

Json repeatedResultOf(Json command, String status, {String? reason}) => {
  'commandId': command['id'],
  'status': 'alreadyProcessed',
  'original': {'status': status, 'reason': ?reason},
};

Json listCommand(
  String id, {
  required String kind,
  String listId = 'list',
  int time = 1000,
  Json? fields,
}) => {
  'id': id,
  'kind': kind,
  'scopeId': listId,
  'dataType': 'shoppingList',
  'recordId': listId,
  'time': time,
  'fields': ?fields,
};

Json itemCommand(
  String id, {
  required String kind,
  int time = 2000,
  Json? fields,
}) => {
  'id': id,
  'kind': kind,
  'scopeId': 'list',
  'dataType': 'shoppingListItem',
  'recordId': 'item',
  'time': time,
  'fields': ?fields,
};

Json personalBlock({List<Json> records = const []}) => {
  'scopeId': personalScopeId,
  'kind': 'personal',
  'fullState': false,
  'records': records,
  'deletedRecords': <Object>[],
  'members': <Object>[],
};

Json listBlock(
  String listId, {
  List<Json> records = const [],
  String memberName = 'Murmli',
}) => {
  'scopeId': listId,
  'kind': 'shoppingList',
  'fullState': false,
  'records': records,
  'deletedRecords': <Object>[],
  'members': [
    {
      'memberId': 'member of $listId',
      'name': memberName,
      'role': 'owner',
      'state': 'active',
      'isOwn': true,
    },
  ],
};

Json listRecord(String listId, {String name = ''}) => {
  'dataType': 'shoppingList',
  'id': listId,
  'fields': {'name': name},
};
