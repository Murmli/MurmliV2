import 'dart:convert';
import 'dart:typed_data';

import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';

import '../device/device_snapshot.dart';
import '../recording/membership/membership_operation.dart';
import '../recording/order/event_span.dart';
import '../recording/parking/parking_rule.dart';
import '../recording/sync_book.dart';
import '../recording/token_state.dart';

typedef Json = Map<String, Object?>;

const personalScopeId = 'personal';
const defaultUserName = 'user 1';

/// Writes exchanges into a book the way the simulated network does.
class ExchangeRecorder {
  final book = SyncBook();

  /// Null outside [overlap].
  List<void Function()>? _waitingRecords;
  var _overlapBegin = 0;

  /// Lets every exchange that [body] records overlap all others and all
  /// operations it records. The operations follow one another.
  void overlap(void Function() body) {
    _overlapBegin = book.takeTick();
    final records = _waitingRecords = [];
    body();
    for (final record in records) {
      record();
    }
    _waitingRecords = null;
  }

  /// The [token] is that of the answer. Without [results] every command is applied.
  void record({
    String deviceName = 'device a',
    String userName = defaultUserName,
    int statusCode = 200,
    List<Json> commands = const [],
    List<Json>? results,
    List<Json> scopes = const [],
    List<Json> removedScopes = const [],
    bool coversAllScopes = false,
    String? token,
    bool hasToken = false,
    int serverTime = 1,
    bool isReceived = true,
    DeliveredFailure? failure,
    EventSpan? span,
  }) {
    void write() => book.record(
      deviceName: deviceName,
      userName: userName,
      request: {
        if (hasToken) 'token': tokenOf(const {}),
        'dataTypes': [
          'shoppingList',
          'shoppingListItem',
          'shoppingCategoryOrder',
          'accountProfile',
          'accountStatus',
          'accountSettings',
          'testNote',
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
        'coversAllScopes': coversAllScopes,
        'token': token ?? tokenOf(const {}),
        'hasMore': false,
        'serverTime': serverTime,
      }),
      isReceived: isReceived,
      failure: failure,
      span: _waitingRecords == null
          ? span
          : EventSpan(_overlapBegin, book.takeTick()),
    );
    if (_waitingRecords case final records?) {
      records.add(write);
    } else {
      write();
    }
  }

  void recordOperation(
    MembershipOperationKind kind, {
    String deviceName = 'device a',
    String userName = defaultUserName,
    String? scopeId = 'list',
    String? invitationId,
    int? expiresAt,
    String? memberId,
    String? displayName,
    String? operationId,
    String? rejection,
    bool isReceived = true,
    int serverTime = 1,
    Set<String> waitingCommandIds = const {},
    EventSpan? span,
  }) => book.recordOperation(
    MembershipOperation(
      deviceName: deviceName,
      userName: userName,
      kind: kind,
      scopeId: scopeId,
      invitationId: invitationId,
      expiresAt: expiresAt,
      memberId: memberId,
      displayName: displayName,
      operationId: operationId,
      rejection: rejection,
      isReceived: isReceived,
      span: span ?? EventSpan(book.takeTick(), book.takeTick()),
      serverTime: serverTime,
      waitingCommandIds: waitingCommandIds,
    ),
  );

  /// Lets the app fail the [command] until it has to park it with an answer
  /// that has the given [removedScopes].
  void park(Json command, {List<Json> removedScopes = const []}) {
    for (var hour = 0; hour < 5; hour++) {
      record(
        hasToken: true,
        removedScopes: hour == 4 ? removedScopes : const [],
        failure: failureOf(command, hour: hour),
      );
    }
  }
}

DeliveredFailure failureOf(Json command, {required int hour}) => (
  command: SyncRequestCommandMapper.fromMap(command),
  deviceTime: DateTime.utc(2026, 1, 1, hour),
);

/// Expects the versions by the id of their scope, a UUID.
String tokenOf(Map<String, ScopeVersion> scopes, {int databaseIdentity = 1}) {
  final bytes = BytesBuilder()
    ..addByte(1)
    ..add(List.filled(16, databaseIdentity));
  for (final MapEntry(key: scopeId, value: (:epoch, :version))
      in scopes.entries) {
    final digits = scopeId.replaceAll('-', '');
    bytes.add([
      for (var index = 0; index < digits.length; index += 2)
        int.parse(digits.substring(index, index + 2), radix: 16),
    ]);
    bytes.add(
      (ByteData(12)
            ..setInt32(0, epoch)
            ..setInt64(4, version))
          .buffer
          .asUint8List(),
    );
  }
  return base64Url.encode(bytes.takeBytes()).replaceAll('=', '');
}

Json resultOf(Json command, String status, {String? reason}) => {
  'commandId': command['id'],
  'status': status,
  'reason': ?reason,
};

RecordedResult serverWriteOf(Json command, String status) => RecordedResult(
  command: SyncRequestCommandMapper.fromMap(command),
  status: SyncResultStatus.values.byName(status),
  reason: null,
);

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

Json noteCommand(
  String id, {
  required String kind,
  int time = 2000,
  Json? fields,
}) => {
  'id': id,
  'kind': kind,
  'scopeId': personalScopeId,
  'dataType': 'testNote',
  'recordId': 'note',
  'time': time,
  'fields': ?fields,
};

Json personalBlock({
  String scopeId = personalScopeId,
  List<Json> records = const [],
  bool fullState = false,
}) => {
  'scopeId': scopeId,
  'kind': 'personal',
  'fullState': fullState,
  'records': records,
  'deletedRecords': <Object>[],
  'members': <Object>[],
};

Json profileRecord({
  String recordId = personalScopeId,
  String displayName = 'Murmli',
}) => {
  'dataType': 'accountProfile',
  'id': recordId,
  'fields': {'displayName': displayName, 'displayNameConfirmed': false},
};

Json statusRecord({String recordId = personalScopeId, bool mayWrite = true}) =>
    {
      'dataType': 'accountStatus',
      'id': recordId,
      'fields': {
        'mayWrite': mayWrite,
        'mayShare': true,
        'mayTakeOverOwnership': true,
        'refundLocked': false,
        'reason': 'test',
      },
    };

Json statusRow({String scopeId = personalScopeId, bool mayWrite = true}) => {
  'scopeId': scopeId,
  'mayWrite': mayWrite,
  'mayShare': true,
  'mayTakeOverOwnership': true,
  'refundLocked': false,
  'reason': 'test',
};

Json listBlock(
  String listId, {
  List<Json> records = const [],
  List<Json> deletedRecords = const [],
  bool fullState = false,
  String memberName = 'Murmli',
  List<Json>? members,
}) => {
  'scopeId': listId,
  'kind': 'shoppingList',
  'fullState': fullState,
  'records': records,
  'deletedRecords': deletedRecords,
  'members':
      members ??
      [
        memberEntry(
          'member of $listId',
          name: memberName,
          role: 'owner',
          isOwn: true,
        ),
      ],
};

Json memberEntry(
  String memberId, {
  required String name,
  String role = 'member',
  String state = 'active',
  bool isOwn = false,
  bool ownershipOffered = false,
}) => {
  'memberId': memberId,
  'name': name,
  'role': role,
  'state': state,
  'isOwn': isOwn,
  'ownershipOffered': ownershipOffered,
};

void addListRows(DeviceSnapshot snapshot, String listId, {String name = ''}) {
  snapshot['sync_scopes']![listId] = {
    'scopeId': listId,
    'kind': 'shoppingList',
  };
  snapshot['shopping_lists']![listId] = {'id': listId, 'name': name};
  snapshot['sync_members']!['$listId/member of $listId'] = {
    'scopeId': listId,
    'memberId': 'member of $listId',
    'name': 'Murmli',
    'role': 'owner',
    'state': 'active',
    'isOwn': true,
    'ownershipOffered': false,
  };
}

Json listRecord(String listId, {String name = ''}) => {
  'dataType': 'shoppingList',
  'id': listId,
  'fields': {'name': name},
};
