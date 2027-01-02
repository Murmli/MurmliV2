import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../recording/account_access/account_access_history.dart';
import '../../recording/sync_book.dart';
import '../membership/expected_membership.dart';
import '../recorded_exchanges.dart';
import 'decision_rules.dart';

const _minute = 60 * 1000;
const _hour = 60 * _minute;
const _serverTime = 10 * _hour;
const _latestTime = _serverTime + 5 * _minute;
const _earliestTime = _serverTime - _hour;

Json _rename({required int time}) => itemCommand(
  'rename',
  kind: 'setFields',
  time: time,
  fields: {'name': 'Sojamilch'},
);

final _createList = listCommand(
  'create list',
  kind: 'create',
  time: _latestTime + 1,
  fields: {'name': 'Einkauf'},
);

void main() {
  late ExchangeRecorder recorder;
  late DecisionRules rules;
  late List<SyncRejectionReason> rejections;

  setUp(() {
    recorder = ExchangeRecorder();
    rejections = [];
    rules = DecisionRules(onRejection: rejections.add, onSharingEffect: (_) {});
  });

  /// The history finds a list missing exactly where the server rejected.
  List<String> judgeRecorded(SyncExchange exchange, {ScopeAccess? access}) =>
      rules.judge(
        exchange,
        exchange.response!,
        accountAccesses: recorder.book.accountAccess.possibleDuring(
          exchange.userName,
          exchange.span,
        ),
        access: (
          beforeResults: [
            for (final result in exchange.response!.results)
              access ??
                  (result.status == SyncResultStatus.rejected
                      ? ScopeAccess.missingScope
                      : ScopeAccess.owner),
          ],
          losses: const {},
        ),
      );

  List<String> judge({
    ScopeAccess? access,
    List<Json> commands = const [],
    List<Json>? results,
    List<Json> removedScopes = const [],
    int serverTime = _serverTime,
    bool isReceived = true,
  }) {
    recorder.record(
      commands: commands,
      results: results,
      removedScopes: removedScopes,
      serverTime: serverTime,
      isReceived: isReceived,
    );
    return judgeRecorded(recorder.book.exchanges.last, access: access);
  }

  List<String> judgeRename({
    required int time,
    required String status,
    String? reason,
  }) {
    final rename = _rename(time: time);
    return judge(
      commands: [rename],
      results: [resultOf(rename, status, reason: reason)],
    );
  }

  void write(String commandId) => rules.noteQueue([
    commandId,
  ], isClockUncorrected: rules.isClockUncorrected('device a'));

  void writeWithWrongClock(String commandId) {
    rules.noteClockChange('device a');
    write(commandId);
  }

  List<String> rejectCreateOfList({List<Json> removedScopes = const []}) {
    writeWithWrongClock('create list');
    return judge(
      commands: [_createList],
      results: [resultOf(_createList, 'rejected', reason: 'clockAhead')],
      removedScopes: removedScopes,
    );
  }

  const removedList = {'scopeId': 'list', 'removedByOwnAccount': false};

  group('command time', () {
    for (final (reason, time) in [
      ('clockAhead', _latestTime + 1),
      ('tooOld', _earliestTime - 1),
    ]) {
      test('judge_${reason}OfUncorrectedClock_IsJustified', () {
        writeWithWrongClock('rename');

        expect(
          judgeRename(time: time, status: 'rejected', reason: reason),
          isEmpty,
        );
        expect(rejections.map((rejection) => rejection.name), [reason]);
      });

      test('judge_${reason}OfCorrectedClock_NamesCommandAndTimes', () {
        rules.noteClockChange('device a');
        judge();
        write('rename');

        expect(judgeRename(time: time, status: 'rejected', reason: reason), [
          allOf(
            contains('device a'),
            contains('command rename (setFields shoppingListItem item)'),
            contains('rejected $reason'),
            contains('the clock of its device was corrected'),
            contains(
              'command time '
              '${DateTime.fromMillisecondsSinceEpoch(time, isUtc: true).toIso8601String()}',
            ),
            contains('server time 1970-01-01T10:00:00.000Z'),
          ),
        ]);
      });

      for (final status in ['applied', 'ignored']) {
        test('judge_${status}DespiteTimeFor_${reason}_IsReported', () {
          writeWithWrongClock('rename');

          expect(judgeRename(time: time, status: status), [
            contains('$status although its time demands $reason'),
          ]);
        });
      }
    }

    test('judge_TimeAtTheLimits_IsAccepted', () {
      for (final time in [_latestTime, _earliestTime]) {
        final command = {..._rename(time: time), 'id': 'rename at $time'};

        expect(judge(commands: [command]), isEmpty);
      }
    });

    test('judge_RejectionWithinTheLimits_IsReported', () {
      for (final (reason, time) in [
        ('clockAhead', _latestTime),
        ('tooOld', _earliestTime),
      ]) {
        final command = {..._rename(time: time), 'id': reason};
        writeWithWrongClock(reason);

        expect(
          judge(
            commands: [command],
            results: [resultOf(command, 'rejected', reason: reason)],
          ),
          [contains('rejected $reason without a cause')],
        );
      }
    });

    test('judge_SwappedReasons_AreReported', () {
      for (final (reason, time) in [
        ('tooOld', _latestTime + 1),
        ('clockAhead', _earliestTime - 1),
      ]) {
        final command = {..._rename(time: time), 'id': reason};
        writeWithWrongClock(reason);

        expect(
          judge(
            commands: [command],
            results: [resultOf(command, 'rejected', reason: reason)],
          ),
          [contains('rejected $reason although its time demands')],
        );
      }
    });

    test('judge_LostAnswer_LeavesTheClockUncorrected', () {
      rules.noteClockChange('device a');
      judge(isReceived: false);
      write('rename');

      expect(
        judgeRename(
          time: _latestTime + 1,
          status: 'rejected',
          reason: 'clockAhead',
        ),
        isEmpty,
      );
    });

    test('judge_AnswerAfterWriting_LeavesTheCommandUncorrected', () {
      writeWithWrongClock('rename');
      judge();
      write('rename');

      expect(
        judgeRename(
          time: _latestTime + 1,
          status: 'rejected',
          reason: 'clockAhead',
        ),
        isEmpty,
      );
    });

    test('judge_ClockChangeAfterWriting_LeavesTheCommandCorrected', () {
      write('rename');
      writeWithWrongClock('rename');

      expect(
        judgeRename(
          time: _latestTime + 1,
          status: 'rejected',
          reason: 'clockAhead',
        ),
        [contains('the clock of its device was corrected')],
      );
    });

    test('judge_RepeatedDecision_IsNotJudgedAgain', () {
      final rename = _rename(time: _serverTime);
      judge(commands: [rename], isReceived: false);

      expect(
        judge(
          commands: [rename],
          results: [repeatedResultOf(rename, 'applied')],
          serverTime: _serverTime + 2 * _hour,
        ),
        isEmpty,
      );
    });
  });

  group('clock jump', () {
    const limits = [
      ('clockAhead', _latestTime + 1),
      ('tooOld', _earliestTime - 1),
    ];

    void jump() {
      recorder.book.noteClockJump();
      rules.noteClockJump();
    }

    test('judge_CommandQueuedBeforeTheJump_MayMissTheTimeLimits', () {
      for (final (reason, time) in limits) {
        final command = {..._rename(time: time), 'id': reason};
        write(reason);
        jump();

        expect(
          judge(
            commands: [command],
            results: [resultOf(command, 'rejected', reason: reason)],
          ),
          isEmpty,
        );
      }
    });

    test('judge_CommandQueuedAfterTheJump_MayNotMissTheTimeLimits', () {
      jump();
      for (final (reason, time) in limits) {
        final command = {..._rename(time: time), 'id': reason};
        write(reason);

        expect(
          judge(
            commands: [command],
            results: [resultOf(command, 'rejected', reason: reason)],
          ),
          [contains('the clock of its device was corrected')],
        );
      }
    });

    test('judge_CommandQueuedBeforeTheJump_NeedsTheReasonOfItsTime', () {
      write('rename');
      jump();

      expect(judgeRename(time: _earliestTime - 1, status: 'applied'), [
        contains('applied although its time demands tooOld'),
      ]);
    });

    test('judge_CommandQueuedBeforeTheJumpWithinTheLimits_IsNoCause', () {
      write('rename');
      jump();

      expect(
        judgeRename(time: _earliestTime, status: 'rejected', reason: 'tooOld'),
        [contains('rejected tooOld without a cause')],
      );
    });

    test('judge_DecisionFromBeforeTheJump_IsJudgedAnew', () {
      final rename = _rename(time: _serverTime);
      judge(commands: [rename], isReceived: false);
      jump();

      expect(
        judge(
          commands: [rename],
          results: [resultOf(rename, 'rejected', reason: 'invalid')],
        ),
        [contains('rejected invalid without a cause')],
      );
    });

    test('judge_RepeatedDeletionOfAList_IsNotJudgedAnew', () {
      final deletion = listCommand('delete', kind: 'delete', time: _serverTime);
      judge(commands: [deletion], isReceived: false);
      jump();

      expect(
        judge(
          commands: [deletion],
          results: [repeatedResultOf(deletion, 'applied')],
          serverTime: _serverTime + 2 * _hour,
        ),
        isEmpty,
      );
    });

    test('judge_AppliedCreateOfAListRejectedAnew_JustifiesNoNoAccess', () {
      final create = {..._createList, 'time': _serverTime};
      judge(commands: [create], isReceived: false);
      write('create list');
      jump();
      const serverTime = _serverTime + 2 * _hour;
      expect(
        judge(
          commands: [create],
          results: [resultOf(create, 'rejected', reason: 'tooOld')],
          serverTime: serverTime,
        ),
        isEmpty,
      );

      final rename = _rename(time: serverTime);
      expect(
        judge(
          commands: [rename],
          results: [resultOf(rename, 'rejected', reason: 'noAccess')],
          serverTime: serverTime,
        ),
        [contains('rejected noAccess without a cause')],
      );
    });
  });

  group('right to write', () {
    final rename = _rename(time: _serverTime);
    final deletion = listCommand('delete', kind: 'delete', time: _serverTime);

    List<String> judgeResult(
      Json command,
      String status, {
      String? reason,
      ScopeAccess? access,
    }) => judge(
      access: access,
      commands: [command],
      results: [resultOf(command, status, reason: reason)],
    );

    for (final (status, reason) in [
      ('applied', null),
      ('ignored', null),
      ('rejected', 'noAccess'),
    ]) {
      test('judge_${reason ?? status}WithoutTheRight_IsReported', () {
        recorder.changeAccess(withoutWriting);

        expect(
          judgeResult(
            rename,
            status,
            reason: reason,
            access: reason == null ? null : ScopeAccess.none,
          ),
          [contains('although the account may not write')],
        );
      });
    }

    test('judge_AccountMayNotWriteWithoutTheRight_IsJustified', () {
      recorder.changeAccess(withoutWriting);

      for (final access in ScopeAccess.values) {
        final command = {...rename, 'id': access.name};
        expect(
          judgeResult(
            command,
            'rejected',
            reason: 'accountMayNotWrite',
            access: access,
          ),
          isEmpty,
        );
      }
    });

    test('judge_AccountMayNotWriteWithTheRight_IsReported', () {
      recorder.changeAccess(withoutSharing);

      expect(judgeResult(rename, 'rejected', reason: 'accountMayNotWrite'), [
        contains('rejected accountMayNotWrite without a cause'),
      ]);
    });

    test('judge_TooOldWithoutTheRight_DemandsTheReasonOfItsTime', () {
      recorder.changeAccess(withoutWriting);
      writeWithWrongClock('rename');
      writeWithWrongClock('other');
      final old = _rename(time: _earliestTime - 1);

      expect(judgeResult(old, 'rejected', reason: 'tooOld'), isEmpty);
      expect(
        judgeResult(
          {...old, 'id': 'other'},
          'rejected',
          reason: 'accountMayNotWrite',
        ),
        [contains('although its time demands tooOld')],
      );
    });

    test('judge_DeletionOfAListWithoutTheRight_FollowsTheAccess', () {
      recorder.changeAccess(withoutWriting);

      for (final (access, status, reason) in [
        (ScopeAccess.owner, 'applied', null),
        (ScopeAccess.member, 'rejected', 'noAccess'),
        (ScopeAccess.none, 'rejected', 'noAccess'),
      ]) {
        expect(
          judgeResult(
            {...deletion, 'id': access.name},
            status,
            reason: reason,
            access: access,
          ),
          isEmpty,
        );
      }
    });

    for (final access in [ScopeAccess.owner, ScopeAccess.member]) {
      test(
        'judge_AccountMayNotWriteForDeletionBy_${access.name}_IsReported',
        () {
          recorder.changeAccess(withoutWriting);

          expect(
            judgeResult(
              deletion,
              'rejected',
              reason: 'accountMayNotWrite',
              access: access,
            ),
            [contains('rejected accountMayNotWrite without a cause')],
          );
        },
      );
    }

    test('judge_RepeatedRejectionAfterTheRightReturned_IsJustified', () {
      recorder.changeAccess(withoutWriting);
      judgeResult(rename, 'rejected', reason: 'accountMayNotWrite');
      recorder.changeAccess(fullAccountAccess);

      expect(
        judge(
          commands: [rename],
          results: [
            repeatedResultOf(rename, 'rejected', reason: 'accountMayNotWrite'),
          ],
        ),
        isEmpty,
      );
    });

    group('change beside the request', () {
      final second = {...rename, 'id': 'second'};
      final old = {..._rename(time: _earliestTime - 1), 'id': 'old'};

      List<String> judgeBesideChange(List<Json> commands, List<Json> results) {
        recorder.overlap(() {
          recorder.changeAccess(withoutWriting);
          recorder.record(
            commands: commands,
            results: results,
            serverTime: _serverTime,
          );
        });
        return judgeRecorded(recorder.book.exchanges.last);
      }

      for (final (status, reason) in [
        ('applied', null),
        ('rejected', 'accountMayNotWrite'),
      ]) {
        test('judge_Both_${status}_IsJustified', () {
          expect(
            judgeBesideChange(
              [rename, second],
              [
                resultOf(rename, status, reason: reason),
                resultOf(second, status, reason: reason),
              ],
            ),
            isEmpty,
          );
        });
      }

      test('judge_AppliedAndAccountMayNotWrite_IsReported', () {
        expect(
          judgeBesideChange(
            [rename, second],
            [
              resultOf(rename, 'applied'),
              resultOf(second, 'rejected', reason: 'accountMayNotWrite'),
            ],
          ),
          contains(contains('no single right to write explains')),
        );
      });

      test('judge_DeletionAndTooOldBesideARejection_TellNothing', () {
        writeWithWrongClock('old');

        expect(
          judgeBesideChange(
            [old, rename, deletion],
            [
              resultOf(old, 'rejected', reason: 'tooOld'),
              resultOf(rename, 'rejected', reason: 'accountMayNotWrite'),
              resultOf(deletion, 'applied'),
            ],
          ),
          isEmpty,
        );
      });
    });
  });

  group('restore', () {
    const removedNew = {'scopeId': 'new', 'removedByOwnAccount': false};

    Json createList(String listId) => listCommand(
      'create $listId',
      kind: 'create',
      listId: listId,
      time: _serverTime,
      fields: {'name': 'Markt'},
    );

    Json renameList(String listId) => listCommand(
      'rename $listId',
      kind: 'setFields',
      listId: listId,
      time: _serverTime,
      fields: {'name': 'Einkauf'},
    );

    List<String> rejectRenameOf(String listId) => judge(
      commands: [renameList(listId)],
      results: [resultOf(renameList(listId), 'rejected', reason: 'noAccess')],
    );

    void takeSnapshot() {
      recorder.book.noteServerSnapshot();
      rules.noteServerSnapshot();
    }

    void restore() {
      recorder.book.noteServerRestore();
      rules.noteServerRestore();
    }

    /// The server creates the list 'old' before the snapshot and 'new' after.
    void loseNewList() {
      judge(commands: [createList('old')]);
      takeSnapshot();
      judge(commands: [createList('new')]);
      restore();
    }

    final noAccessWithoutCause = [
      contains('rejected noAccess without a cause'),
    ];
    final removalWithoutCause = [contains('no restore lost it')];

    test('judge_LostList_JustifiesNoAccessAndRemoval', () {
      loseNewList();

      expect(rejectRenameOf('new'), isEmpty);
      expect(judge(removedScopes: [removedNew]), isEmpty);
    });

    test('judge_ListCreatedAndDeletedSinceTheSnapshot_JustifiesBoth', () {
      takeSnapshot();
      judge(
        commands: [
          createList('new'),
          listCommand(
            'delete',
            kind: 'delete',
            listId: 'new',
            time: _serverTime,
          ),
        ],
      );
      restore();

      expect(rejectRenameOf('new'), isEmpty);
      expect(judge(removedScopes: [removedNew]), isEmpty);
    });

    test('judge_ListOfTheSnapshot_JustifiesNeither', () {
      loseNewList();

      expect(rejectRenameOf('old'), noAccessWithoutCause);
      expect(
        judge(
          removedScopes: [
            {...removedNew, 'scopeId': 'old'},
          ],
        ),
        removalWithoutCause,
      );
    });

    test('judge_NewListWithoutRestore_JustifiesNeither', () {
      takeSnapshot();
      judge(commands: [createList('new')]);

      expect(rejectRenameOf('new'), noAccessWithoutCause);
      expect(judge(removedScopes: [removedNew]), removalWithoutCause);
    });

    test('judge_RecreatedList_JustifiesNeitherAfterItsCreate', () {
      loseNewList();
      final results = [
        resultOf(createList('new'), 'applied'),
        resultOf(renameList('new'), 'rejected', reason: 'noAccess'),
      ];

      expect(
        judge(
          commands: [createList('new'), renameList('new')],
          results: results,
        ),
        noAccessWithoutCause,
      );
      // Another device may have been answered before the create.
      expect(judge(removedScopes: [removedNew]), isEmpty);

      rules.forgetRecreatedLists();
      expect(judge(removedScopes: [removedNew]), removalWithoutCause);
    });

    test('judge_DeletionSinceTheSnapshot_JustifiesNeitherAnyMore', () {
      final deletion = listCommand(
        'delete',
        kind: 'delete',
        listId: 'old',
        time: _serverTime,
      );
      judge(commands: [createList('old')]);
      takeSnapshot();
      judge(commands: [deletion]);
      restore();

      expect(rejectRenameOf('old'), noAccessWithoutCause);
      expect(
        judge(
          removedScopes: [
            {...removedNew, 'scopeId': 'old'},
          ],
        ),
        removalWithoutCause,
      );
    });

    test('judge_RejectedCreateSinceTheSnapshot_JustifiesNoAccessNoMore', () {
      takeSnapshot();
      rejectCreateOfList();
      restore();

      expect(
        judgeRename(time: _serverTime, status: 'rejected', reason: 'noAccess'),
        noAccessWithoutCause,
      );
    });

    test('judge_DecisionSinceTheSnapshot_IsJudgedAnew', () {
      final rename = _rename(time: _serverTime);
      takeSnapshot();
      judge(commands: [rename], isReceived: false);
      restore();

      expect(
        judge(
          commands: [rename],
          results: [resultOf(rename, 'rejected', reason: 'invalid')],
        ),
        [contains('rejected invalid without a cause')],
      );
    });

    test('judge_DecisionFromBeforeTheSnapshot_IsNotJudgedAnew', () {
      final rename = _rename(time: _serverTime);
      judge(commands: [rename], isReceived: false);
      takeSnapshot();
      restore();

      expect(
        judge(
          commands: [rename],
          results: [repeatedResultOf(rename, 'applied')],
          serverTime: _serverTime + 2 * _hour,
        ),
        isEmpty,
      );
    });
  });

  group('noAccess', () {
    test('judge_AfterRejectedCreateOfTheList_IsJustified', () {
      expect(rejectCreateOfList(), isEmpty);

      expect(
        judgeRename(time: _serverTime, status: 'rejected', reason: 'noAccess'),
        isEmpty,
      );
    });

    test('judge_AfterDeletionOfTheList_IsJustified', () {
      judge(
        commands: [listCommand('delete', kind: 'delete', time: _serverTime)],
      );

      expect(
        judgeRename(time: _serverTime, status: 'rejected', reason: 'noAccess'),
        isEmpty,
      );
    });

    test('judge_BeforeANotedDeletionOfTheList_IsJustified', () {
      recorder.record(
        commands: [listCommand('delete', kind: 'delete', time: _serverTime)],
        serverTime: _serverTime,
      );
      rules.noteLists(recorder.book.exchanges.last.response!);

      expect(
        judgeRename(time: _serverTime, status: 'rejected', reason: 'noAccess'),
        isEmpty,
      );
    });

    test('judge_WithoutRejectedCreateOrDeletion_IsReported', () {
      judge(
        commands: [
          {..._createList, 'time': _serverTime},
        ],
      );

      expect(
        judgeRename(time: _serverTime, status: 'rejected', reason: 'noAccess'),
        [contains('rejected noAccess without a cause')],
      );
    });

    test('judge_OtherReasonAfterRejectedCreate_IsReported', () {
      rejectCreateOfList();

      expect(
        judgeRename(time: _serverTime, status: 'rejected', reason: 'invalid'),
        [contains('rejected invalid without a cause')],
      );
    });
  });

  group('access', () {
    final rename = _rename(time: _serverTime);

    for (final (access, isAllowed) in [
      (ScopeAccess.owner, true),
      (ScopeAccess.member, true),
      (ScopeAccess.none, false),
      (ScopeAccess.missingScope, false),
    ]) {
      test('judge_AppliedCommandWith_${access.name}_'
          '${isAllowed ? 'IsJustified' : 'IsReported'}', () {
        expect(
          judge(commands: [rename], access: access),
          isAllowed ? isEmpty : [contains('although the user lacked the')],
        );
      });
    }

    test('judge_RejectedCommandOfAMember_IsReported', () {
      expect(
        judge(
          commands: [rename],
          results: [resultOf(rename, 'rejected', reason: 'noAccess')],
          access: ScopeAccess.member,
        ),
        [contains('rejected noAccess without a cause')],
      );
    });

    test('judge_Repetition_IsNotJudgedAgain', () {
      recorder.record(
        commands: [rename],
        serverTime: _serverTime,
        isReceived: false,
      );

      expect(
        judge(
          commands: [rename],
          results: [repeatedResultOf(rename, 'applied')],
          access: ScopeAccess.none,
        ),
        isEmpty,
      );
    });
  });

  group('after parking', () {
    List<String> judgeParking(Json command) {
      recorder.park(command);
      return [
        for (final exchange in recorder.book.exchanges)
          ...judgeRecorded(exchange),
      ];
    }

    List<String> judgeAnswerWithoutList() {
      final rename = _rename(time: _serverTime);
      return judge(
        commands: [rename],
        results: [resultOf(rename, 'rejected', reason: 'noAccess')],
        removedScopes: [removedList],
      );
    }

    test('judge_ListWithParkedCreate_IsJustified', () {
      expect(judgeParking(_createList), isEmpty);
      expect(judgeAnswerWithoutList(), isEmpty);
    });

    test('judge_ParkedCreateTheServerHadApplied_IsReported', () {
      judge(
        commands: [
          {..._createList, 'time': _serverTime},
        ],
        isReceived: false,
      );
      recorder.park(_createList);
      expect(judgeRecorded(recorder.book.exchanges.last), isEmpty);

      expect(judgeAnswerWithoutList(), [
        contains('without a cause'),
        contains('never rejected or parked'),
      ]);
    });

    test('judge_ListWithParkedRename_IsReported', () {
      judgeParking(listCommand('rename list', kind: 'setFields'));

      expect(judgeAnswerWithoutList(), [
        contains('without a cause'),
        contains('never rejected or parked'),
      ]);
    });
  });

  group('removed scope', () {
    test('judge_AfterRejectedCreateOfTheList_IsJustified', () {
      expect(rejectCreateOfList(removedScopes: [removedList]), isEmpty);
    });

    test('judge_WithoutRejectedCreate_IsReported', () {
      expect(judge(removedScopes: [removedList]), [
        allOf(contains('scope list'), contains('never rejected')),
      ]);
    });
  });
}
