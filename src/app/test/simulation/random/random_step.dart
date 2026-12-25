import 'dart:math';

const _rawValues = 1 << 32;
const _maxClockAdvanceMilliseconds = 8000;

/// The raw values of one step. What they mean depends on the state of the run.
typedef RandomStep = ({
  int device,
  Duration clockAdvance,
  int action,
  int target,
  int content,
});

enum RandomAction {
  createList(weight: 1),
  addItem(weight: 4),
  setChecked(weight: 5),
  synchronize(weight: 5),
  attemptRoundOffline(weight: 1),
  goOffline(weight: 1),
  comeOnline(weight: 2);

  const RandomAction({required this.weight});

  final int weight;
}

/// Draws every value of a step, used or not, so that the steps of a seed
/// depend neither on the state of the run nor on its length.
class RandomStepGenerator {
  RandomStepGenerator(int seed) : _random = Random(seed);

  final Random _random;

  RandomStep next() => (
    device: _random.nextInt(_rawValues),
    clockAdvance: Duration(
      milliseconds: _random.nextInt(_maxClockAdvanceMilliseconds + 1),
    ),
    action: _random.nextInt(_rawValues),
    target: _random.nextInt(_rawValues),
    content: _random.nextInt(_rawValues),
  );
}

RandomAction pickAction(int value, {required Set<RandomAction> possible}) =>
    pickTarget(value, [
      for (final action in RandomAction.values)
        if (possible.contains(action))
          for (var share = 0; share < action.weight; share++) action,
    ]);

T pickTarget<T>(int value, List<T> targets) => targets[value % targets.length];
