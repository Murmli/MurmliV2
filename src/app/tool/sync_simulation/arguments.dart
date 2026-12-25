const _command = 'fvm dart run tool/sync_simulation.dart';
const simulationUsage =
    'Usage: $_command [--seeds 17 or --seeds 1-200] '
    '[--steps 1 to $_maximumSteps]';

// The simulated time of a run has to stay under the one hour the server keeps
// its data.
const _maximumSteps = 400;

const _seedsOption = '--seeds';
const _stepsOption = '--steps';

typedef SimulationSelection = ({
  SeedRange seeds,
  int steps,
  bool includesFixedFlow,
});

class SeedRange {
  const SeedRange(this.first, this.last);

  /// Reads `17` or `1-200`, the form [toString] writes.
  factory SeedRange.parse(String text) {
    final ends = [for (final end in text.split('-')) _positiveInteger(end)];
    return switch (ends) {
      [final seed?] => SeedRange(seed, seed),
      [final first?, final last?] when first <= last => SeedRange(first, last),
      [_?, _?] => throw const FormatException(
        'the range ends before it starts',
      ),
      _ => throw const FormatException(
        'needs a positive number such as 17 or a range such as 1-200',
      ),
    };
  }

  final int first;
  final int last;

  int get count => last - first + 1;

  Iterable<int> get numbers =>
      Iterable.generate(count, (index) => first + index);

  @override
  String toString() => first == last ? '$first' : '$first-$last';
}

int parseSteps(String text) => switch (_positiveInteger(text)) {
  final steps? when steps <= _maximumSteps => steps,
  _ => throw const FormatException('needs a number from 1 to $_maximumSteps'),
};

/// The name of the test that runs [seed].
String seedTestName(int seed) => 'seed $seed';

/// The time the test of one seed may take.
Duration seedLimit(int steps) =>
    const Duration(minutes: 1) + const Duration(milliseconds: 500) * steps;

String repeatCommand({required int seed, required int steps}) =>
    '$_command $_seedsOption $seed $_stepsOption $steps';

SimulationSelection parseArguments(List<String> arguments) {
  final values = <String, String>{};
  for (var index = 0; index < arguments.length; index += 2) {
    final option = arguments[index];
    if (option != _seedsOption && option != _stepsOption) {
      throw FormatException('Unknown argument $option');
    }
    if (values.containsKey(option)) {
      throw FormatException('The argument $option is given more than once');
    }
    final value = arguments.elementAtOrNull(index + 1);
    if (value == null || value.startsWith('--')) {
      throw FormatException('The argument $option needs a value');
    }
    values[option] = value;
  }
  final seeds = values[_seedsOption];
  final steps = values[_stepsOption];
  return (
    seeds: seeds == null
        ? const SeedRange(1, 5)
        : _parseValue(_seedsOption, seeds, SeedRange.parse),
    steps: steps == null ? 100 : _parseValue(_stepsOption, steps, parseSteps),
    includesFixedFlow: seeds == null,
  );
}

T _parseValue<T>(String option, String value, T Function(String) parse) {
  try {
    return parse(value);
  } on FormatException catch (error) {
    throw FormatException('Invalid argument $option $value: ${error.message}');
  }
}

int? _positiveInteger(String text) =>
    RegExp(r'^[1-9][0-9]*$').hasMatch(text) ? int.tryParse(text) : null;
