import 'package:app/app/core/database/app_database.dart';

import '../device/device_snapshot.dart';
import '../recording/membership/membership_operation.dart';
import '../recording/order/event_span.dart';
import 'device_observation.dart';
import 'expected_rows.dart';
import 'recorded_exchanges.dart';

typedef Person = ({String deviceName, String userName});

const anna = (deviceName: 'device a', userName: 'user 1');
const ben = (deviceName: 'device b', userName: 'user 2');
const tabletOfBen = (deviceName: 'device c', userName: 'user 2');
const cleo = (deviceName: 'device d', userName: 'user 3');

const displayNames = {'user 1': 'Anna', 'user 2': 'Ben', 'user 3': 'Cleo'};
const invitationExpiry = 1000;

const milk = {
  'name': 'Milch',
  'quantity': null,
  'unit': null,
  'category': 'dairy',
  'language': 'de',
};
final createItem = itemCommand('create item', kind: 'create', fields: milk);
final deleteItem = itemCommand('delete item', kind: 'delete');
final deleteList = listCommand('delete list', kind: 'delete');

const removed = {'scopeId': 'list', 'removedByOwnAccount': false};
const removedByOwnAccount = {'scopeId': 'list', 'removedByOwnAccount': true};
const removalNotice = SyncNoticeRow(
  id: 1,
  kind: 'removedScope',
  scopeId: 'list',
  createdAt: 1,
);

Json renameItem(String id, {int time = 3000, String name = 'Sojamilch'}) =>
    itemCommand(id, kind: 'setFields', time: time, fields: {'name': name});

Json entryOf(
  String userName, {
  required Person viewer,
  String? memberId,
  String? name,
  String role = 'member',
  String state = 'active',
  bool ownershipOffered = false,
}) => memberEntry(
  memberId ?? 'id of $userName',
  name: name ?? displayNames[userName]!,
  role: role,
  state: state,
  isOwn: userName == viewer.userName,
  ownershipOffered: ownershipOffered,
);

DeviceObservation observationOf(
  Person person, {
  DeviceSnapshot? snapshot,
  List<SyncNoticeRow> notices = const [],
  bool isSignedIn = true,
}) => (
  name: person.deviceName,
  userName: person.userName,
  isSignedIn: isSignedIn,
  snapshot: snapshot ?? emptySnapshot(),
  queue: const [],
  notices: notices,
  problems: const [],
  truncatedAnswerCount: 0,
  parkedCommands: const [],
);

/// Writes what the devices of Anna, Ben and Cleo do to the list of Anna.
class SharingRecorder extends ExchangeRecorder {
  /// Every device syncs its personal scope, then Anna creates the list, with
  /// the [commands] in the same request.
  void begin({List<Json> commands = const []}) {
    for (final person in [anna, ben, tabletOfBen, cleo]) {
      final scopeId = 'personal scope of ${person.userName}';
      answer(
        person,
        scopes: [
          personalBlock(
            scopeId: scopeId,
            records: [
              profileRecord(
                recordId: scopeId,
                displayName: displayNames[person.userName]!,
              ),
            ],
          ),
        ],
      );
    }
    answerWithAnnaOnly(
      commands: [
        listCommand('create list', kind: 'create', fields: {'name': 'Einkauf'}),
        ...commands,
      ],
    );
  }

  void answer(
    Person person, {
    bool hasToken = false,
    bool coversAllScopes = false,
    List<Json> commands = const [],
    List<Json>? results,
    List<Json> scopes = const [],
    List<Json> removedScopes = const [],
  }) => record(
    deviceName: person.deviceName,
    userName: person.userName,
    hasToken: hasToken,
    coversAllScopes: coversAllScopes,
    commands: commands,
    results: results,
    scopes: scopes,
    removedScopes: removedScopes,
  );

  void answerWithList(
    Person viewer,
    List<Json> members, {
    List<Json> commands = const [],
    List<Json>? results,
  }) => answer(
    viewer,
    commands: commands,
    results: results,
    scopes: [listBlock('list', members: members)],
  );

  void answerWithBoth(
    Person viewer, {
    String? memberIdOfBen,
    List<Json> commands = const [],
  }) => answerWithList(viewer, [
    entryOf('user 1', viewer: viewer, role: 'owner'),
    entryOf('user 2', viewer: viewer, memberId: memberIdOfBen),
  ], commands: commands);

  void answerWithAnnaOnly({List<Json> commands = const []}) => answerWithList(
    anna,
    [entryOf('user 1', viewer: anna, role: 'owner')],
    commands: commands,
  );

  void answerWithFormerBen({String name = 'Ben'}) => answerWithList(anna, [
    entryOf('user 1', viewer: anna, role: 'owner'),
    entryOf('user 2', viewer: anna, name: name, state: 'former'),
  ]);

  void operate(
    Person person,
    MembershipOperationKind kind, {
    String? invitationId,
    String? memberId,
    String? operationId,
    String? rejection,
    int serverTime = 1,
    Set<String> waitingCommandIds = const {},
    EventSpan? span,
  }) => recordOperation(
    kind,
    deviceName: person.deviceName,
    userName: person.userName,
    invitationId: invitationId,
    expiresAt: invitationExpiry,
    memberId: memberId,
    operationId: operationId,
    rejection: rejection,
    serverTime: serverTime,
    waitingCommandIds: waitingCommandIds,
    span: span,
  );

  void invite({String invitationId = 'invitation'}) => operate(
    anna,
    MembershipOperationKind.createInvitation,
    invitationId: invitationId,
  );

  void join(Person person) =>
      operate(person, MembershipOperationKind.join, invitationId: 'invitation');

  void leave() => operate(ben, MembershipOperationKind.leave);

  void removeBen({
    String memberId = 'id of user 2',
    String? operationId,
    String? rejection,
    EventSpan? span,
  }) => operate(
    anna,
    MembershipOperationKind.removeMember,
    memberId: memberId,
    operationId: operationId,
    rejection: rejection,
    span: span,
  );

  void offerToBen({String? rejection}) => operate(
    anna,
    MembershipOperationKind.offerOwnership,
    memberId: 'id of user 2',
    rejection: rejection,
  );

  void acceptOffer({String? rejection}) => operate(
    ben,
    MembershipOperationKind.acceptOwnershipOffer,
    rejection: rejection,
  );

  void rename(Person person, String displayName) => recordOperation(
    MembershipOperationKind.changeDisplayName,
    deviceName: person.deviceName,
    userName: person.userName,
    scopeId: null,
    displayName: displayName,
  );
}
