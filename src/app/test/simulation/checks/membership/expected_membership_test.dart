import 'package:app/app/core/database/app_database.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../device/device_snapshot.dart';
import '../../recording/membership/membership_operation.dart';
import '../device_observation.dart';
import '../expected_rows.dart';
import '../expected_state.dart';
import '../recorded_exchanges.dart';
import '../run_checks.dart';
import 'sharing_attempt.dart';
import 'sharing_effect.dart';

const _anna = (deviceName: 'device a', userName: 'user 1');
const _ben = (deviceName: 'device b', userName: 'user 2');
const _tabletOfBen = (deviceName: 'device c', userName: 'user 2');
const _cleo = (deviceName: 'device d', userName: 'user 3');

const _names = {'user 1': 'Anna', 'user 2': 'Ben', 'user 3': 'Cleo'};
const _expiresAt = 1000;

typedef _Person = ({String deviceName, String userName});

const _milk = {
  'name': 'Milch',
  'quantity': null,
  'unit': null,
  'category': 'dairy',
  'language': 'de',
};

final _createItem = itemCommand('create item', kind: 'create', fields: _milk);
final _deleteItem = itemCommand('delete item', kind: 'delete');
final _rename = itemCommand(
  'rename',
  kind: 'setFields',
  time: 3000,
  fields: {'name': 'Sojamilch'},
);
final _deleteList = listCommand('delete list', kind: 'delete');

const _removed = {'scopeId': 'list', 'removedByOwnAccount': false};
const _removedByOwnAccount = {'scopeId': 'list', 'removedByOwnAccount': true};

const _removalNotice = SyncNoticeRow(
  id: 1,
  kind: 'removedScope',
  scopeId: 'list',
  createdAt: 1,
);

void main() {
  late ExchangeRecorder recorder;
  late RunChecks checks;
  late List<SharingEffect> effects;

  void answer(
    _Person person, {
    bool hasToken = false,
    bool coversAllScopes = false,
    List<Json> commands = const [],
    List<Json>? results,
    List<Json> scopes = const [],
    List<Json> removedScopes = const [],
  }) => recorder.record(
    deviceName: person.deviceName,
    userName: person.userName,
    hasToken: hasToken,
    coversAllScopes: coversAllScopes,
    commands: commands,
    results: results,
    scopes: scopes,
    removedScopes: removedScopes,
  );

  void operate(
    _Person person,
    MembershipOperationKind kind, {
    String? invitationId,
    String? memberId,
    String? operationId,
    String? rejection,
    int serverTime = 1,
    Set<String> waitingCommandIds = const {},
  }) => recorder.recordOperation(
    kind,
    deviceName: person.deviceName,
    userName: person.userName,
    invitationId: invitationId,
    expiresAt: _expiresAt,
    memberId: memberId,
    operationId: operationId,
    rejection: rejection,
    serverTime: serverTime,
    waitingCommandIds: waitingCommandIds,
  );

  Json entryOf(
    String userName, {
    required _Person viewer,
    String? memberId,
    String? name,
    String role = 'member',
    String state = 'active',
    bool ownershipOffered = false,
  }) => memberEntry(
    memberId ?? 'id of $userName',
    name: name ?? _names[userName]!,
    role: role,
    state: state,
    isOwn: userName == viewer.userName,
    ownershipOffered: ownershipOffered,
  );

  void answerWithList(
    _Person viewer,
    List<Json> members, {
    List<Json> commands = const [],
  }) => answer(
    viewer,
    commands: commands,
    scopes: [listBlock('list', members: members)],
  );

  void answerWithBoth(
    _Person viewer, {
    String memberIdOfBen = 'id of user 2',
    List<Json> commands = const [],
  }) => answerWithList(viewer, [
    entryOf('user 1', viewer: viewer, role: 'owner'),
    entryOf('user 2', viewer: viewer, memberId: memberIdOfBen),
  ], commands: commands);

  void answerWithAnnaOnly() =>
      answerWithList(_anna, [entryOf('user 1', viewer: _anna, role: 'owner')]);

  void invite({String invitationId = 'invitation'}) => operate(
    _anna,
    MembershipOperationKind.createInvitation,
    invitationId: invitationId,
  );

  void join(_Person person) =>
      operate(person, MembershipOperationKind.join, invitationId: 'invitation');

  void removeBen({String memberId = 'id of user 2', String? operationId}) =>
      operate(
        _anna,
        MembershipOperationKind.removeMember,
        memberId: memberId,
        operationId: operationId,
      );

  void offerToBen() => operate(
    _anna,
    MembershipOperationKind.offerOwnership,
    memberId: 'id of user 2',
  );

  void renameBen() => recorder.recordOperation(
    MembershipOperationKind.changeDisplayName,
    deviceName: _ben.deviceName,
    userName: _ben.userName,
    scopeId: null,
    displayName: 'Benno',
  );

  void leave() => operate(_ben, MembershipOperationKind.leave);

  void shareWithBen() {
    invite();
    join(_ben);
    answerWithBoth(_ben);
    answerWithBoth(_anna);
  }

  DeviceSnapshot serverState(String userName) {
    final state = ExpectedState();
    final operations = [...recorder.book.membershipOperations];
    for (final exchange in recorder.book.exchanges) {
      while (operations.isNotEmpty &&
          operations.first.span.endedBefore(exchange.span)) {
        state.applyOperation(operations.removeAt(0));
      }
      state.apply(exchange);
    }
    operations.forEach(state.applyOperation);
    return state.snapshot(userName);
  }

  DeviceObservation observed(
    _Person person, {
    DeviceSnapshot? snapshot,
    List<SyncNoticeRow> notices = const [],
    bool isSignedIn = true,
  }) => (
    name: person.deviceName,
    userName: person.userName,
    isSignedIn: isSignedIn,
    snapshot: snapshot ?? serverState(person.userName),
    queue: const [],
    notices: notices,
    problems: const [],
    truncatedAnswerCount: 0,
    parkedCommands: const [],
  );

  /// Checks what was recorded without looking at one of its devices.
  void judge() => checks.checkStep(
    observed(
      (deviceName: 'another device', userName: 'another user'),
      snapshot: emptySnapshot(),
      isSignedIn: false,
    ),
  );

  Matcher reports(String text) => throwsA(
    isA<TestFailure>().having(
      (failure) => failure.message,
      'message',
      contains(text),
    ),
  );

  setUp(() {
    recorder = ExchangeRecorder();
    effects = [];
    checks = RunChecks(
      recorder.book,
      onRejection: (_) {},
      onSharingEffect: effects.add,
    );
    for (final person in [_anna, _ben, _tabletOfBen, _cleo]) {
      final scopeId = 'personal scope of ${person.userName}';
      answer(
        person,
        scopes: [
          personalBlock(
            scopeId: scopeId,
            records: [
              profileRecord(
                recordId: scopeId,
                displayName: _names[person.userName]!,
              ),
            ],
          ),
        ],
      );
    }
    answerWithList(
      _anna,
      [entryOf('user 1', viewer: _anna, role: 'owner')],
      commands: [
        listCommand('create list', kind: 'create', fields: {'name': 'Einkauf'}),
      ],
    );
  });

  test('joining shows the list to both users with the own entry of each', () {
    shareWithBen();

    judge();
    final members = serverState('user 2')['sync_members']!;
    expect(
      members.map((key, row) => MapEntry(key, (row['role'], row['isOwn']))),
      {
        'list/id of user 1': ('owner', false),
        'list/id of user 2': ('member', true),
      },
    );
  });

  test('an answer without a member who joined is reported', () {
    invite();
    join(_ben);
    answerWithAnnaOnly();

    expect(judge, reports('members of list are wrong'));
  });

  test('an own entry with the id learned for another user is reported', () {
    invite();
    join(_ben);
    answerWithBoth(_anna);
    answerWithList(_ben, [
      entryOf('user 1', viewer: _ben, role: 'owner'),
      entryOf('user 2', viewer: _ben, memberId: 'other id'),
    ]);

    expect(judge, reports('members of list are wrong'));
  });

  group('the end of a membership', () {
    test('removal demands one notice on every device that knew the list', () {
      shareWithBen();
      removeBen();
      answer(_ben, removedScopes: [_removed]);
      answer(_tabletOfBen);

      checks
        ..checkStep(observed(_ben, notices: [_removalNotice]))
        ..checkStep(observed(_tabletOfBen));
      expect(
        () => checks.checkStep(observed(_ben)),
        reports('missing removedScope'),
      );
    });

    test('an answer that keeps silent about the removal is reported', () {
      shareWithBen();
      removeBen();
      answer(_ben);

      expect(judge, reports('does not remove the scope list'));
    });

    test('a removal told to a device that never got the list is reported', () {
      shareWithBen();
      removeBen();
      answer(_tabletOfBen, removedScopes: [_removed]);

      expect(judge, reports('which the device does not know'));
    });

    test('a removal while the user is in the list is reported', () {
      shareWithBen();
      answer(_ben, removedScopes: [_removed]);

      expect(judge, reports('which its user still sees'));
    });

    test('leaving stays the own doing when the owner deletes the list', () {
      shareWithBen();
      leave();
      answer(
        _anna,
        commands: [_deleteList],
        removedScopes: [_removedByOwnAccount],
      );
      answer(_ben, removedScopes: [_removedByOwnAccount]);

      checks.checkStep(observed(_ben));
      expect(effects, contains(SharingEffect.deletionAfterLeaving));
    });

    test('leaving told as a removal by another account is reported', () {
      shareWithBen();
      leave();
      answer(_ben, removedScopes: [_removed]);

      expect(judge, reports('although the user deleted or left it'));
    });

    test('removal after leaving and joining again demands a notice', () {
      shareWithBen();
      leave();
      join(_ben);
      answerWithBoth(_ben, memberIdOfBen: 'new id');
      removeBen(memberId: 'new id');
      answer(_ben, removedScopes: [_removed]);

      checks.checkStep(observed(_ben, notices: [_removalNotice]));
      expect(effects, [SharingEffect.rejoinAfterLeaving]);
    });

    test('leaving after a removal and joining again demands no notice', () {
      shareWithBen();
      removeBen();
      answerWithAnnaOnly();
      invite();
      join(_ben);
      answerWithBoth(_ben, memberIdOfBen: 'new id');
      leave();
      answer(_ben, removedScopes: [_removedByOwnAccount]);

      checks.checkStep(observed(_ben));
      expect(effects, [SharingEffect.rejoinAfterRemoval]);
    });

    test('the end of sharing removes the list from the members', () {
      shareWithBen();
      operate(_anna, MembershipOperationKind.endSharing);
      answerWithAnnaOnly();
      answer(_ben, removedScopes: [_removed]);

      checks
        ..checkStep(observed(_anna))
        ..checkStep(observed(_ben, notices: [_removalNotice]));
    });
  });

  group('a former member', () {
    void answerWithFormerBen(String name) => answerWithList(_anna, [
      entryOf('user 1', viewer: _anna, role: 'owner'),
      entryOf('user 2', viewer: _anna, name: name, state: 'former'),
    ]);

    test('stays while an item names them', () {
      shareWithBen();
      answerWithBoth(_ben, commands: [_createItem]);
      leave();
      answerWithFormerBen('Ben');
      judge();

      answerWithAnnaOnly();
      expect(judge, reports('members of list are wrong'));
    });

    group('whom no item names any more', () {
      setUp(() {
        shareWithBen();
        answerWithBoth(_ben, commands: [_createItem]);
        leave();
        answerWithFormerBen('Ben');
        answer(_anna, commands: [_deleteItem]);
        answerWithFormerBen('Ben');
      });

      test('stays until the server cleans up', () {
        answerWithAnnaOnly();

        expect(judge, reports('members of list are wrong'));
      });

      test('vanishes with the cleanup after a clock jump', () {
        checks.noteClockJump();
        answerWithAnnaOnly();
        judge();

        answerWithFormerBen('Ben');
        expect(judge, reports('members of list are wrong'));
      });

      test('does not outlast the cleanup after a clock jump', () {
        checks.noteClockJump();
        answerWithFormerBen('Ben');

        expect(judge, reports('members of list are wrong'));
      });
    });

    test('vanishes at once without an item', () {
      shareWithBen();
      leave();
      answerWithFormerBen('Ben');

      expect(judge, reports('members of list are wrong'));
    });

    test('vanishes at once although the list is theirs originally', () {
      shareWithBen();
      offerToBen();
      operate(_ben, MembershipOperationKind.acceptOwnershipOffer);
      operate(_anna, MembershipOperationKind.leave);
      answerWithList(_ben, [entryOf('user 2', viewer: _ben, role: 'owner')]);

      expect(judge, returnsNormally);
    });

    for (final (description, commands, memberId, matcher) in [
      (
        'with own items',
        [_createItem],
        'new id',
        reports('members of list are wrong'),
      ),
      ('with own items', [_createItem], 'id of user 2', returnsNormally),
      ('without a reference', <Json>[], 'new id', returnsNormally),
      (
        'without a reference',
        <Json>[],
        'id of user 2',
        reports('members of list are wrong'),
      ),
    ]) {
      test('joining again $description under the $memberId', () {
        shareWithBen();
        answerWithBoth(_ben, commands: commands);
        leave();
        join(_ben);
        answerWithBoth(_ben, memberIdOfBen: memberId);

        expect(judge, matcher);
      });
    }

    test('keeps the name a change no longer reaches', () {
      shareWithBen();
      answerWithBoth(_ben, commands: [_createItem]);
      leave();
      renameBen();
      answerWithFormerBen('Ben');
      judge();

      answerWithFormerBen('Benno');
      expect(judge, reports('members of list are wrong'));
    });
  });

  test('a changed name reaches the profile and the active entries', () {
    shareWithBen();
    renameBen();
    answerWithList(_anna, [
      entryOf('user 1', viewer: _anna, role: 'owner'),
      entryOf('user 2', viewer: _anna, name: 'Benno'),
    ]);
    judge();
    expect(serverState('user 2')['account_profiles']!.values.single, {
      'scopeId': 'personal scope of user 2',
      'displayName': 'Benno',
      'displayNameConfirmed': true,
    });

    answerWithBoth(_anna);
    expect(judge, reports('members of list are wrong'));
  });

  group('changedBy', () {
    void changeAndLeave() {
      shareWithBen();
      answerWithBoth(_anna, commands: [_createItem]);
      answerWithBoth(_ben, commands: [_rename]);
      leave();
      answerWithList(_anna, [
        entryOf('user 1', viewer: _anna, role: 'owner'),
        entryOf('user 2', viewer: _anna, state: 'former'),
      ]);
    }

    test('is the member whose command won last, also a former one', () {
      changeAndLeave();

      expect(
        serverState('user 1')['shopping_list_items']!['item']!['changedBy'],
        'id of user 2',
      );
      checks.checkStep(observed(_anna));
    });

    test('is reported when the device shows another member', () {
      changeAndLeave();
      final snapshot = serverState('user 1');
      snapshot['shopping_list_items']!['item']!['changedBy'] = 'id of user 1';

      expect(
        () => checks.checkStep(observed(_anna, snapshot: snapshot)),
        reports('item.changedBy'),
      );
    });
  });

  group('ownership', () {
    List<Json> membersWithOffer({
      required _Person viewer,
      required String? offeredTo,
    }) => [
      for (final userName in _names.keys)
        entryOf(
          userName,
          viewer: viewer,
          role: userName == 'user 1' ? 'owner' : 'member',
          ownershipOffered: userName == offeredTo,
        ),
    ];

    test('only the owner and the recipient see the offer', () {
      shareWithBen();
      join(_cleo);
      offerToBen();
      for (final (viewer, offeredTo) in [
        (_anna, 'user 2'),
        (_ben, 'user 2'),
        (_cleo, null),
      ]) {
        answerWithList(
          viewer,
          membersWithOffer(viewer: viewer, offeredTo: offeredTo),
        );
      }
      judge();

      answerWithList(
        _cleo,
        membersWithOffer(viewer: _cleo, offeredTo: 'user 2'),
      );
      expect(judge, reports('ownershipOffered'));
    });

    test('a new offer replaces the open one', () {
      shareWithBen();
      join(_cleo);
      answerWithList(_anna, membersWithOffer(viewer: _anna, offeredTo: null));
      offerToBen();
      operate(
        _anna,
        MembershipOperationKind.offerOwnership,
        memberId: 'id of user 3',
      );
      answerWithList(
        _anna,
        membersWithOffer(viewer: _anna, offeredTo: 'user 3'),
      );
      judge();

      operate(_ben, MembershipOperationKind.acceptOwnershipOffer);
      expect(judge, reports('ownership-offer-not-found'));
    });

    test('an offer ends with the membership', () {
      shareWithBen();
      answerWithBoth(_ben, commands: [_createItem]);
      offerToBen();
      leave();
      join(_ben);
      answerWithBoth(_ben);

      expect(judge, returnsNormally);
    });

    group('accepted', () {
      setUp(() {
        shareWithBen();
        offerToBen();
        operate(_ben, MembershipOperationKind.acceptOwnershipOffer);
      });

      void answerWithSwappedRoles({
        List<Json> commands = const [],
        List<Json>? results,
      }) => answer(
        _anna,
        commands: commands,
        results: results,
        scopes: [
          listBlock(
            'list',
            members: [
              entryOf('user 1', viewer: _anna),
              entryOf('user 2', viewer: _anna, role: 'owner'),
            ],
          ),
        ],
      );

      test('swaps the roles', () {
        answerWithSwappedRoles();
        judge();
        expect(effects, [SharingEffect.acceptedOffer]);

        answerWithBoth(_anna);
        expect(judge, reports('members of list are wrong'));
      });

      test('ends the invitations', () {
        operate(
          _cleo,
          MembershipOperationKind.join,
          invitationId: 'invitation',
        );

        expect(judge, reports('invitation-not-found'));
      });

      test('rejects a deletion of the former owner and keeps the list', () {
        answerWithSwappedRoles(
          commands: [_deleteList],
          results: [resultOf(_deleteList, 'rejected', reason: 'noAccess')],
        );
        judge();

        expect(serverState('user 2')['shopping_lists'], contains('list'));
        expect(effects, contains(SharingEffect.formerOwnerDeletionRejected));
      });

      test('an applied deletion of the former owner is reported', () {
        answer(
          _anna,
          commands: [_deleteList],
          removedScopes: [_removedByOwnAccount],
        );

        expect(judge, reports('although the user lacked the access'));
      });
    });
  });

  group('commands', () {
    test('noAccess after a removal is justified', () {
      shareWithBen();
      removeBen();
      answer(
        _ben,
        commands: [_rename],
        results: [resultOf(_rename, 'rejected', reason: 'noAccess')],
        removedScopes: [_removed],
      );

      expect(judge, returnsNormally);
    });

    test('noAccess for a member is reported', () {
      shareWithBen();
      answerWithBoth(_anna, commands: [_createItem]);
      answer(
        _ben,
        commands: [_rename],
        results: [resultOf(_rename, 'rejected', reason: 'noAccess')],
      );

      expect(judge, reports('without a cause'));
    });

    test('an applied command after a removal is reported', () {
      shareWithBen();
      removeBen();
      answer(_ben, commands: [_createItem], removedScopes: [_removed]);

      expect(judge, reports('device b of user 2 has access to the scope list'));
    });

    test('an ignored command to a list deleted before is reported', () {
      shareWithBen();
      answer(
        _anna,
        commands: [_deleteList],
        removedScopes: [_removedByOwnAccount],
      );
      answer(
        _ben,
        commands: [_rename],
        results: [resultOf(_rename, 'ignored')],
        removedScopes: [_removed],
      );

      expect(judge, reports('although the user lacked the access'));
    });
  });

  group('decisions about operations', () {
    for (final (kind, person, memberId, rejection) in [
      (
        MembershipOperationKind.createInvitation,
        _cleo,
        null,
        'scope-not-found',
      ),
      (MembershipOperationKind.createInvitation, _ben, null, 'not-scope-owner'),
      (MembershipOperationKind.revokeInvitation, _ben, null, 'not-scope-owner'),
      (
        MembershipOperationKind.removeMember,
        _ben,
        'id of user 1',
        'not-scope-owner',
      ),
      (
        MembershipOperationKind.removeMember,
        _anna,
        'id of user 3',
        'member-not-found',
      ),
      (
        MembershipOperationKind.removeMember,
        _anna,
        'id of user 1',
        'member-not-found',
      ),
      (MembershipOperationKind.leave, _anna, null, 'owner-cannot-leave'),
      (MembershipOperationKind.leave, _cleo, null, 'scope-not-found'),
      (MembershipOperationKind.endSharing, _ben, null, 'not-scope-owner'),
      (
        MembershipOperationKind.offerOwnership,
        _anna,
        'id of user 1',
        'member-not-found',
      ),
      (
        MembershipOperationKind.withdrawOwnershipOffer,
        _ben,
        null,
        'not-scope-owner',
      ),
      (
        MembershipOperationKind.acceptOwnershipOffer,
        _ben,
        null,
        'ownership-offer-not-found',
      ),
      (
        MembershipOperationKind.declineOwnershipOffer,
        _cleo,
        null,
        'scope-not-found',
      ),
    ]) {
      test('${kind.name} by ${person.userName} for $memberId demands '
          '$rejection', () {
        shareWithBen();
        operate(person, kind, memberId: memberId, rejection: rejection);
        judge();

        operate(person, kind, memberId: memberId);
        expect(judge, reports(rejection));
      });
    }

    test('a rejection without a cause is reported', () {
      shareWithBen();
      operate(
        _anna,
        MembershipOperationKind.removeMember,
        memberId: 'id of user 2',
        rejection: 'member-not-found',
      );

      expect(judge, reports('instead of applying it'));
    });

    test('an invitation of a deleted list is unknown', () {
      invite();
      answer(
        _anna,
        commands: [_deleteList],
        removedScopes: [_removedByOwnAccount],
      );
      join(_ben);

      expect(judge, reports('invitation-not-found'));
    });

    test('an invitation to a list of a deleted account is unknown', () {
      invite();
      judge();
      checks.endAccount(_anna.userName);
      join(_ben);

      expect(judge, reports('invitation-not-found'));
    });

    test('only a valid invitation counts towards the limit', () {
      for (var number = 1; number <= 10; number++) {
        invite(invitationId: 'invitation $number');
      }
      operate(
        _anna,
        MembershipOperationKind.createInvitation,
        rejection: 'invitation-limit-reached',
      );
      operate(
        _anna,
        MembershipOperationKind.revokeInvitation,
        invitationId: 'invitation 1',
      );
      invite(invitationId: 'invitation 11');
      judge();

      invite(invitationId: 'invitation 12');
      expect(judge, reports('invitation-limit-reached'));
    });

    test('an invitation expires, but not for a member', () {
      shareWithBen();
      for (final (person, rejection) in [
        (_ben, null),
        (_cleo, 'invitation-expired'),
      ]) {
        operate(
          person,
          MembershipOperationKind.join,
          invitationId: 'invitation',
          rejection: rejection,
          serverTime: _expiresAt,
        );
      }

      expect(judge, returnsNormally);
    });

    test('leaving ends no invitation, removing ends all', () {
      shareWithBen();
      leave();
      join(_ben);
      judge();

      answerWithBoth(_ben, memberIdOfBen: 'new id');
      removeBen(memberId: 'new id');
      join(_ben);
      expect(judge, reports('invitation-not-found'));
    });

    test('a repetition gets the first decision and changes nothing', () {
      shareWithBen();
      removeBen(operationId: 'removal');
      answerWithAnnaOnly();
      invite();
      join(_ben);
      answerWithBoth(_ben, memberIdOfBen: 'new id');
      removeBen(operationId: 'removal');
      answerWithBoth(_anna, memberIdOfBen: 'new id');

      expect(judge, returnsNormally);
    });

    test('a repetition with another decision is reported', () {
      shareWithBen();
      removeBen(operationId: 'removal');
      operate(
        _anna,
        MembershipOperationKind.removeMember,
        memberId: 'id of user 2',
        operationId: 'removal',
        rejection: 'member-not-found',
      );

      expect(judge, reports('the repeated removeMember'));
    });

    test('an operation counts although its answer was lost', () {
      invite();
      recorder.recordOperation(
        MembershipOperationKind.join,
        deviceName: _ben.deviceName,
        userName: _ben.userName,
        invitationId: 'invitation',
        operationId: 'join',
        isReceived: false,
      );
      answerWithBoth(_anna);
      operate(
        _ben,
        MembershipOperationKind.join,
        invitationId: 'invitation',
        operationId: 'join',
      );
      judge();

      expect(effects, [SharingEffect.repetitionAfterLostAnswer]);
    });
  });

  group('waiting commands', () {
    void leaveWhileWaiting() => operate(
      _ben,
      MembershipOperationKind.leave,
      operationId: 'leave',
      waitingCommandIds: {'rename'},
    );

    test('leaving while a command of the list waits is reported', () {
      shareWithBen();
      leaveWhileWaiting();

      expect(judge, reports('command rename of the scope still waited'));
    });

    test('a repetition may have a later command waiting', () {
      shareWithBen();
      operate(_ben, MembershipOperationKind.leave, operationId: 'leave');
      leaveWhileWaiting();

      expect(judge, returnsNormally);
    });
  });

  test('only an open invitation has to be listed', () {
    void checkMissing({
      String invitationId = 'invitation',
      int serverTime = _expiresAt - 1,
    }) {
      judge();
      checks.checkSharing(
        SharingAttempt(
          deviceName: _anna.deviceName,
          userName: _anna.userName,
          kind: MembershipOperationKind.revokeInvitation,
          outcome: SharingOutcome.invitationNotListed,
          operations: const [],
          listId: 'list',
          invitationId: invitationId,
        ),
        device: observed(_anna),
        serverTime: DateTime.fromMillisecondsSinceEpoch(serverTime),
      );
    }

    shareWithBen();
    expect(checkMissing, reports('the invitation invitation is open'));
    checkMissing(serverTime: _expiresAt);
    checkMissing(invitationId: 'unknown');

    removeBen();
    checkMissing();
  });

  group('a clock jump', () {
    test('makes a repeated operation a new one', () {
      shareWithBen();
      removeBen(operationId: 'removal');
      answerWithAnnaOnly();
      invite();
      join(_ben);
      answerWithBoth(_ben, memberIdOfBen: 'new id');
      judge();
      checks.noteClockJump();

      removeBen(memberId: 'new id', operationId: 'removal');
      answerWithAnnaOnly();
      expect(judge, returnsNormally);
    });

    for (final (memberId, matcher) in [
      ('new id', returnsNormally),
      ('id of user 2', reports('members of list are wrong')),
    ]) {
      test('makes the cleanup remove a former member no item names, who joins '
          'again with the $memberId', () {
        shareWithBen();
        answerWithBoth(_ben, commands: [_createItem]);
        leave();
        answer(_anna, commands: [_deleteItem]);
        judge();
        checks.noteClockJump();
        join(_ben);
        answerWithBoth(_ben, memberIdOfBen: memberId);

        expect(judge, matcher);
      });
    }

    test('expires an invitation instead of making it unknown', () {
      invite();
      judge();
      checks.noteClockJump();
      void joinTooLate(String rejection) => operate(
        _ben,
        MembershipOperationKind.join,
        invitationId: 'invitation',
        rejection: rejection,
        serverTime: _expiresAt,
      );
      joinTooLate('invitation-expired');
      judge();

      joinTooLate('invitation-not-found');
      expect(judge, reports('invitation-expired'));
    });
  });

  group('a restore', () {
    late Map<String, DeviceSnapshot> inSnapshot;

    void takeSnapshot() {
      judge();
      checks.noteServerSnapshot();
      inSnapshot = {
        for (final userName in _names.keys) userName: serverState(userName),
      };
    }

    void restore() {
      judge();
      effects.clear();
      checks.noteServerRestore();
    }

    DeviceObservation observedInSnapshot(
      _Person person, {
      List<SyncNoticeRow> notices = const [],
    }) => observed(
      person,
      snapshot: inSnapshot[person.userName],
      notices: notices,
    );

    /// The first answer after the restore.
    void answerInFull(
      _Person person, {
      List<Json>? members,
      List<Json> removedScopes = const [],
    }) => recorder.record(
      deviceName: person.deviceName,
      userName: person.userName,
      hasToken: true,
      coversAllScopes: true,
      scopes: [
        if (members != null)
          listBlock('list', members: members, fullState: true),
      ],
      removedScopes: removedScopes,
      token: tokenOf(const {}, databaseIdentity: 2),
    );

    List<Json> bothSeenBy(_Person viewer) => [
      entryOf('user 1', viewer: viewer, role: 'owner'),
      entryOf('user 2', viewer: viewer),
    ];

    test('undoes a join and takes the list with a notice', () {
      invite();
      takeSnapshot();
      join(_ben);
      answerWithBoth(_ben);
      restore();
      expect(effects, [SharingEffect.joinUndoneByRestore]);

      answerInFull(_ben, removedScopes: [_removed]);
      checks.checkStep(observedInSnapshot(_ben, notices: [_removalNotice]));
    });

    test('takes a list without a notice from whoever had left it before', () {
      shareWithBen();
      leave();
      takeSnapshot();
      join(_ben);
      answerWithBoth(_ben, memberIdOfBen: 'new id');
      restore();

      answerInFull(_ben, removedScopes: [_removedByOwnAccount]);
      checks.checkStep(observedInSnapshot(_ben));
    });

    test('has to name a list it takes even in an answer about all', () {
      invite();
      takeSnapshot();
      join(_ben);
      answerWithBoth(_ben);
      restore();

      answerInFull(_ben);
      expect(judge, reports('does not remove the scope list'));
    });

    test('undoes a removal and brings the list back', () {
      shareWithBen();
      takeSnapshot();
      removeBen();
      answer(_ben, removedScopes: [_removed]);
      restore();
      expect(effects, [SharingEffect.removalUndoneByRestore]);

      answerInFull(_ben, members: bothSeenBy(_ben));
      checks.checkStep(observedInSnapshot(_ben, notices: [_removalNotice]));
    });

    test('undoes a transfer', () {
      shareWithBen();
      offerToBen();
      takeSnapshot();
      operate(_ben, MembershipOperationKind.acceptOwnershipOffer);
      restore();
      expect(effects, [SharingEffect.transferUndoneByRestore]);

      operate(
        _ben,
        MembershipOperationKind.createInvitation,
        rejection: 'not-scope-owner',
      );
      operate(_ben, MembershipOperationKind.acceptOwnershipOffer);
      expect(judge, returnsNormally);
    });

    test('undoes a change of the name in the profile and the entries', () {
      shareWithBen();
      takeSnapshot();
      renameBen();
      restore();

      answerInFull(_ben, members: bothSeenBy(_ben));
      checks.checkStep(observedInSnapshot(_ben));
    });

    test('forgets only the operations since the snapshot', () {
      shareWithBen();
      operate(
        _cleo,
        MembershipOperationKind.leave,
        operationId: 'before',
        rejection: 'scope-not-found',
      );
      takeSnapshot();
      join(_cleo);
      removeBen(operationId: 'since');
      restore();

      join(_cleo);
      operate(
        _cleo,
        MembershipOperationKind.leave,
        operationId: 'before',
        rejection: 'scope-not-found',
      );
      removeBen(operationId: 'since');
      judge();

      removeBen();
      expect(judge, reports('member-not-found'));
    });

    test('forgets a new invitation and opens a revoked one again', () {
      invite();
      takeSnapshot();
      operate(
        _anna,
        MembershipOperationKind.revokeInvitation,
        invitationId: 'invitation',
      );
      invite(invitationId: 'new invitation');
      restore();
      join(_ben);
      operate(
        _cleo,
        MembershipOperationKind.join,
        invitationId: 'new invitation',
        rejection: 'invitation-not-found',
      );

      expect(judge, returnsNormally);
    });
  });

  group('the deletion of an account', () {
    void endAccount(_Person person) {
      judge();
      effects.clear();
      checks
        ..checkStep(
          observed(person, snapshot: emptySnapshot(), isSignedIn: false),
        )
        ..endAccount(person.userName);
    }

    void answerWithFormerBen({String memberId = 'id of user 2'}) =>
        answerWithList(_anna, [
          entryOf('user 1', viewer: _anna, role: 'owner'),
          entryOf('user 2', viewer: _anna, memberId: memberId, state: 'former'),
        ]);

    test('ends the lists of the owner for the members with a notice', () {
      shareWithBen();
      endAccount(_anna);
      expect(effects, [SharingEffect.ownerAccountDeleted]);

      answer(
        _ben,
        commands: [_rename],
        results: [resultOf(_rename, 'rejected', reason: 'noAccess')],
        removedScopes: [_removed],
      );
      checks.checkStep(
        observed(
          _ben,
          snapshot: {
            ...serverState('user 2'),
            for (final table in [
              'sync_scopes',
              'sync_members',
              'shopping_lists',
            ])
              table: {
                for (final MapEntry(:key, :value) in serverState(
                  'user 2',
                )[table]!.entries)
                  if (!key.startsWith('list')) key: value,
              },
          },
          notices: [_removalNotice],
        ),
      );
    });

    test('ends a list without a notice for whoever had left it before', () {
      shareWithBen();
      leave();
      endAccount(_anna);
      answer(_ben, removedScopes: [_removed]);

      expect(judge, reports('although the user deleted or left it'));
    });

    test('ends a list in spite of an open offer', () {
      shareWithBen();
      offerToBen();
      endAccount(_anna);
      expect(effects, [
        SharingEffect.ownerAccountDeleted,
        SharingEffect.ownerAccountDeletedWithOpenOffer,
      ]);

      operate(
        _ben,
        MembershipOperationKind.acceptOwnershipOffer,
        rejection: 'scope-not-found',
      );
      expect(judge, returnsNormally);
    });

    test('of the former owner leaves an accepted list', () {
      shareWithBen();
      offerToBen();
      operate(_ben, MembershipOperationKind.acceptOwnershipOffer);
      endAccount(_anna);
      expect(effects, [
        SharingEffect.memberAccountDeleted,
        SharingEffect.formerOwnerAccountDeleted,
      ]);

      answerWithList(_ben, [entryOf('user 2', viewer: _ben, role: 'owner')]);
      expect(judge, returnsNormally);
    });

    test('leaves the items of a member and the entry they name', () {
      shareWithBen();
      answerWithBoth(_ben, commands: [_createItem]);
      endAccount(_ben);
      expect(effects, [SharingEffect.memberAccountDeleted]);

      answerWithFormerBen();
      judge();
      answerWithAnnaOnly();
      expect(judge, reports('members of list are wrong'));
    });

    test('removes the entry of a member no item names', () {
      shareWithBen();
      endAccount(_ben);
      answerWithFormerBen();

      expect(judge, reports('names id of user 2 of a deleted account'));
    });

    test('keeps what the member deleted in the list deleted', () {
      shareWithBen();
      answerWithBoth(_ben, commands: [_createItem, _deleteItem]);
      endAccount(_ben);
      final createAgain = itemCommand(
        'create again',
        kind: 'create',
        time: 3000,
        fields: _milk,
      );
      answer(
        _anna,
        commands: [createAgain],
        results: [resultOf(createAgain, 'ignored')],
      );

      expect(judge, returnsNormally);
    });

    group('lets the next account join', () {
      void joinAgain(List<Json> entriesOfBen) {
        join(_ben);
        answerWithList(_ben, [
          entryOf('user 1', viewer: _ben, role: 'owner'),
          ...entriesOfBen,
        ]);
      }

      final former = memberEntry('id of user 2', name: 'Ben', state: 'former');
      Json ownEntry(String memberId) =>
          memberEntry(memberId, name: 'Benno', isOwn: true);

      test('with a new entry beside the former one', () {
        shareWithBen();
        answerWithBoth(_ben, commands: [_createItem]);
        endAccount(_ben);
        joinAgain([former, ownEntry('new id')]);

        expect(judge, returnsNormally);
        expect(effects, [SharingEffect.memberAccountDeleted]);
      });

      test('but never with the entry of the deleted one', () {
        shareWithBen();
        answerWithBoth(_ben, commands: [_createItem]);
        endAccount(_ben);
        joinAgain([ownEntry('id of user 2')]);

        expect(judge, reports('members of list are wrong'));
      });

      test('nor with that entry after its last item is gone', () {
        shareWithBen();
        answerWithBoth(_ben, commands: [_createItem]);
        endAccount(_ben);
        answer(_anna, commands: [_deleteItem]);
        answerWithAnnaOnly();
        joinAgain([ownEntry('id of user 2')]);

        expect(judge, reports('members of list are wrong'));
      });
    });
  });

  test('a copy of the state keeps its members and invitations', () {
    shareWithBen();
    final state = ExpectedState();
    final book = recorder.book;
    book.exchanges.take(5).forEach(state.apply);
    book.membershipOperations.forEach(state.applyOperation);
    book.exchanges.skip(5).forEach(state.apply);
    final before = state.snapshot('user 1');
    final copy = ExpectedState.copyOf(state);

    offerToBen();
    removeBen();
    book.membershipOperations.skip(2).forEach(state.applyOperation);

    expect(state.snapshot('user 1'), isNot(before));
    expect(copy.snapshot('user 1'), before);
    String? rejectionIn(ExpectedState state) => state.rejectionOfJoin(
      'user 3',
      invitationId: 'invitation',
      serverTime: 1,
    );
    expect(rejectionIn(state), 'invitation-not-found');
    expect(rejectionIn(copy), isNull);
  });
}
