import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:flutter_test/flutter_test.dart';

import 'repetition_rule.dart';

void main() {
  late RepetitionRule rule;

  setUp(() => rule = RepetitionRule());

  /// Records the answer to a request that began when the book had
  /// [precedingCount] exchanges.
  void answer(
    SyncResultStatus status, {
    required int index,
    required int precedingCount,
    String deviceName = 'device a',
    bool isAnotherOpen = false,
  }) => rule.check(
    deviceName,
    [SyncCommandResult(commandId: 'command', status: status)],
    position: (index: index, precedingCount: precedingCount),
    isAnotherOpen: isAnotherOpen,
  );

  Matcher throwsNaming(String text) => throwsA(
    isA<StateError>().having(
      (error) => error.message,
      'message',
      allOf(contains('command'), contains(text)),
    ),
  );

  const repeated = SyncResultStatus.alreadyProcessed;
  const applied = SyncResultStatus.applied;

  for (final (first, second) in [(applied, repeated), (repeated, applied)]) {
    test('check_OverlappingRequests_${first.name}_Then_${second.name}_'
        'IsAllowed', () {
      answer(first, index: 0, precedingCount: 0, isAnotherOpen: true);

      expect(
        () => answer(second, index: 1, precedingCount: 0),
        returnsNormally,
      );
    });
  }

  test('check_OverlappingRequestsBothDecide_Throws', () {
    answer(applied, index: 0, precedingCount: 0, isAnotherOpen: true);

    expect(
      () => answer(applied, index: 1, precedingCount: 0),
      throwsNaming('instead of already processed'),
    );
  });

  test('check_OverlappingRequestsBothRepeat_ThrowsWithTheLast', () {
    answer(repeated, index: 0, precedingCount: 0, isAnotherOpen: true);

    expect(
      () => answer(repeated, index: 1, precedingCount: 0),
      throwsNaming('never gave it a final result'),
    );
  });

  test('check_RepetitionWithoutOpenRequest_ThrowsAtOnce', () {
    expect(
      () => answer(repeated, index: 0, precedingCount: 0),
      throwsNaming('never gave it a final result'),
    );
  });

  test('check_DecisionOfARequestAfterTheRepetition_DoesNotExplainIt', () {
    answer(repeated, index: 0, precedingCount: 0, isAnotherOpen: true);

    expect(
      () => answer(applied, index: 1, precedingCount: 1),
      throwsNaming('never gave it a final result'),
    );
  });

  test('check_FailureOfAnOverlappingRequest_IsAllowed', () {
    answer(applied, index: 0, precedingCount: 0, isAnotherOpen: true);

    expect(
      () => answer(SyncResultStatus.failed, index: 1, precedingCount: 0),
      returnsNormally,
    );
  });

  test('check_FailureOfALaterRequest_Throws', () {
    answer(applied, index: 0, precedingCount: 0, isAnotherOpen: true);

    expect(
      () => answer(SyncResultStatus.failed, index: 1, precedingCount: 1),
      throwsNaming('instead of already processed'),
    );
  });

  group('after forgetting the decision', () {
    void decideAndForget({Set<String> keptCommandIds = const {}}) {
      answer(applied, index: 0, precedingCount: 0);
      rule.forgetDecisions(keptCommandIds: keptCommandIds);
    }

    test('check_NewDecision_IsAllowedAndBindsAgain', () {
      decideAndForget();
      answer(SyncResultStatus.rejected, index: 1, precedingCount: 1);

      expect(
        () => answer(SyncResultStatus.rejected, index: 2, precedingCount: 2),
        throwsNaming('instead of already processed'),
      );
      expect(
        () => answer(repeated, index: 2, precedingCount: 2),
        returnsNormally,
      );
    });

    test('check_Repetition_Throws', () {
      decideAndForget();

      expect(
        () => answer(repeated, index: 1, precedingCount: 1),
        throwsNaming('had to forget it'),
      );
    });

    test('check_KeptDecision_StillBinds', () {
      decideAndForget(keptCommandIds: {'command'});

      expect(
        () => answer(repeated, index: 1, precedingCount: 1),
        returnsNormally,
      );
      expect(
        () => answer(applied, index: 2, precedingCount: 2),
        throwsNaming('instead of already processed'),
      );
    });
  });

  group('after going back to a snapshot', () {
    test('check_DecisionSinceTheSnapshot_BindsNoMoreUntilTheNextOne', () {
      rule.noteServerSnapshot();
      answer(applied, index: 0, precedingCount: 0);
      rule.noteServerRestore();
      answer(applied, index: 1, precedingCount: 1);

      expect(
        () => answer(applied, index: 2, precedingCount: 2),
        throwsNaming('instead of already processed'),
      );
    });

    test('check_RepetitionOfADecisionSinceTheSnapshot_Throws', () {
      rule.noteServerSnapshot();
      answer(applied, index: 0, precedingCount: 0);
      rule.noteServerRestore();

      expect(
        () => answer(repeated, index: 1, precedingCount: 1),
        throwsNaming('had to forget it'),
      );
    });

    test('check_DecisionFromBeforeTheSnapshot_StillBinds', () {
      answer(applied, index: 0, precedingCount: 0);
      rule
        ..noteServerSnapshot()
        ..noteServerRestore();

      expect(
        () => answer(repeated, index: 1, precedingCount: 1),
        returnsNormally,
      );
      expect(
        () => answer(applied, index: 2, precedingCount: 2),
        throwsNaming('instead of already processed'),
      );
    });
  });
}
