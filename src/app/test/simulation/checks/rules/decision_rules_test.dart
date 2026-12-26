import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:flutter_test/flutter_test.dart';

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
    rules = DecisionRules(onRejection: rejections.add);
  });

  List<String> judge({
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
    final exchange = recorder.book.exchanges.last;
    return rules.judge(exchange, exchange.response!);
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
