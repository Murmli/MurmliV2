import 'package:flutter_test/flutter_test.dart';

import 'random_run.dart';
import 'random_step.dart';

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

  test('a failure names seed, position, error and the last 20 lines', () {
    final message = describeFailure(
      seed: 17,
      position: 'step 25',
      error: StateError('the original error'),
      protocol: [for (var step = 1; step <= 25; step++) 'line $step.'],
    );

    expect(
      message,
      allOf(
        contains('seed 17'),
        contains('step 25'),
        contains('the original error'),
        contains('line 6.'),
        contains('line 25.'),
        isNot(contains('line 5.')),
      ),
    );
  });
}
