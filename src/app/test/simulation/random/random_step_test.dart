import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/arguments.dart';
import 'random_run.dart';
import 'random_step.dart';

const _itemActions = {
  RandomAction.editItem,
  RandomAction.setChecked,
  RandomAction.checkHeld,
  RandomAction.takeBackCheck,
  RandomAction.deleteItem,
  RandomAction.deleteItemHeld,
  RandomAction.deleteCheckedItems,
  RandomAction.clearList,
};

const _noteActions = {
  RandomAction.changeNoteTitle,
  RandomAction.changeNoteStyle,
  RandomAction.deleteNote,
};

void main() {
  List<RandomStep> draw(int seed, int count) {
    final generator = RandomStepGenerator(seed);
    return [for (var index = 0; index < count; index++) generator.next()];
  }

  test('a longer run of a seed starts with the steps of a shorter one', () {
    expect(draw(17, 400).take(100), draw(17, 100));
  });

  test('a seed keeps the steps it had in earlier versions', () {
    expect(draw(17, 2), [
      (
        device: 1147165398,
        clockAdvance: const Duration(milliseconds: 7269),
        action: 1408152497,
        target: 2244205725,
        content: 4033212632,
      ),
      (
        device: 2057566924,
        clockAdvance: const Duration(milliseconds: 2710),
        action: 2250204055,
        target: 980016252,
        content: 4051792605,
      ),
    ]);
  });

  test('the actions possible in a step leave the later steps unchanged', () {
    List<RandomStep> drawWith(Set<RandomAction> possible) {
      final generator = RandomStepGenerator(17);
      return [
        for (var index = 0; index < 100; index++)
          () {
            final step = generator.next();
            pickAction(step.action, possible: possible);
            return step;
          }(),
      ];
    }

    expect(
      drawWith({RandomAction.comeOnline}),
      drawWith(RandomAction.values.toSet()),
    );
  });

  test('two seeds draw different steps', () {
    expect(draw(17, 100), isNot(draw(18, 100)));
  });

  test('only possible actions are picked, each of them at some point', () {
    const possible = {
      RandomAction.createList,
      RandomAction.setChecked,
      RandomAction.goOffline,
    };

    final picked = {
      for (final step in draw(17, 10000))
        pickAction(step.action, possible: possible),
    };

    expect(picked, possible);
  });

  test('the seeds 1 to 200 pick every action at least once', () {
    final picked = {
      for (var seed = 1; seed <= 200; seed++)
        for (final step in draw(seed, 400))
          pickAction(step.action, possible: RandomAction.values.toSet()),
    };

    expect(picked, RandomAction.values.toSet());
  });

  group('possibleActions', () {
    DeviceCondition condition({
      bool isSignedIn = true,
      bool isOffline = false,
      int listCount = 0,
      int? possibleListCount,
      bool hasItems = false,
      bool isUndoOffered = false,
      int noteCount = 0,
    }) => (
      isSignedIn: isSignedIn,
      isOffline: isOffline,
      listCount: listCount,
      possibleListCount: possibleListCount ?? listCount,
      hasItem: hasItems,
      hasUncheckedItem: hasItems,
      hasCheckedItem: hasItems,
      isUndoOffered: isUndoOffered,
      isTakeBackOffered: hasItems,
      hasNote: noteCount > 0,
      possibleNoteCount: noteCount,
    );

    test('a signed-in device with network offers everything it can do', () {
      expect(
        possibleActions(
          condition(
            listCount: 2,
            hasItems: true,
            isUndoOffered: true,
            noteCount: 1,
          ),
        ),
        RandomAction.values.toSet().difference({
          RandomAction.signIn,
          RandomAction.attemptRoundOffline,
          RandomAction.comeOnline,
        }),
      );
    });

    test('a signed-out device only signs in, restarts or goes offline', () {
      expect(possibleActions(condition(isSignedIn: false)), {
        RandomAction.signIn,
        RandomAction.restart,
        RandomAction.goOffline,
      });
    });

    test('a signed-out device without network cannot sign in', () {
      expect(possibleActions(condition(isSignedIn: false, isOffline: true)), {
        RandomAction.restart,
        RandomAction.comeOnline,
      });
    });

    test('a device without network writes but does not synchronize', () {
      expect(
        possibleActions(
          condition(
            isOffline: true,
            listCount: 2,
            hasItems: true,
            isUndoOffered: true,
            noteCount: 1,
          ),
        ),
        RandomAction.values.toSet().difference({
          RandomAction.signIn,
          RandomAction.synchronize,
          RandomAction.requestFullState,
          RandomAction.sendToBackground,
          RandomAction.goOffline,
        }),
      );
    });

    test('a device without a list creates one but changes none', () {
      final possible = possibleActions(condition());

      expect(possible, contains(RandomAction.createList));
      expect(
        possible.intersection({
          RandomAction.openList,
          RandomAction.renameList,
          RandomAction.deleteList,
          RandomAction.addItem,
          RandomAction.undoDeletion,
          ..._itemActions,
        }),
        isEmpty,
      );
    });

    test('a device without an item adds one but changes none', () {
      final possible = possibleActions(
        condition(listCount: 1, isUndoOffered: true),
      );

      expect(
        possible,
        containsAll([RandomAction.addItem, RandomAction.undoDeletion]),
      );
      expect(possible.intersection(_itemActions), isEmpty);
    });

    test('a device with eight possible lists creates no further one', () {
      expect(
        possibleActions(condition(listCount: 8)),
        isNot(contains(RandomAction.createList)),
      );
      expect(
        possibleActions(condition(listCount: 1, possibleListCount: 8)),
        allOf(
          isNot(contains(RandomAction.createList)),
          contains(RandomAction.renameList),
        ),
      );
    });

    test('a device without a note creates one but changes none', () {
      final possible = possibleActions(condition());

      expect(possible, contains(RandomAction.createNote));
      expect(possible.intersection(_noteActions), isEmpty);
    });

    test('a device creates its 13th note but no further one', () {
      expect(
        possibleActions(condition(noteCount: 12)),
        contains(RandomAction.createNote),
      );
      expect(
        possibleActions(condition(noteCount: 13)),
        allOf(
          isNot(contains(RandomAction.createNote)),
          containsAll(_noteActions),
        ),
      );
    });
  });

  test('a failure names run, position, error and the last 20 lines', () {
    final message = describeFailure(
      run: (seed: 17, mode: SimulationMode.concurrent),
      position: 'step 25',
      error: StateError('the original error'),
      protocol: [for (var step = 1; step <= 25; step++) 'line $step.'],
    );

    expect(
      message,
      allOf(
        contains('seed 17 (concurrent)'),
        contains('step 25'),
        contains('the original error'),
        contains('line 6.'),
        contains('line 25.'),
        isNot(contains('line 5.')),
      ),
    );
  });
}
