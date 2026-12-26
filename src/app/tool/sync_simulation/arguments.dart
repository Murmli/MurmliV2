const _command = 'fvm dart run tool/sync_simulation.dart';
const simulationUsage =
    'Usage: $_command [--seeds 17 or --seeds 1-200] '
    '[--steps 1 to $_maximumSteps] '
    '[--mode $_modeNames]';

// The simulated time of a run has to stay under the one hour the server keeps
// its data.
const _maximumSteps = 400;

const _modeNames = 'sequential|concurrent|overlapping';

const _seedsOption = '--seeds';
const _stepsOption = '--steps';
const _modeOption = '--mode';

enum SimulationMode {
  /// The devices take their steps one after the other.
  sequential,

  /// The devices take their steps of a batch at the same time.
  concurrent,

  /// Like [concurrent], and a device can act while one of its own rounds runs.
  overlapping,
}

/// One run of [seed].
typedef SeedRun = ({int seed, SimulationMode mode});

typedef SimulationSelection = ({
  SeedRange seeds,
  int steps,
  List<SimulationMode> modes,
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

List<SimulationMode> parseModes(String text) => [
  for (final name in text.split(',')) _parseMode(name),
];

SimulationMode _parseMode(String name) =>
    SimulationMode.values.asNameMap()[name] ??
    (throw const FormatException('needs one of $_modeNames'));

/// The modes of a seed follow each other.
List<SeedRun> seedRunsOf(SeedRange seeds, List<SimulationMode> modes) => [
  for (final seed in seeds.numbers)
    for (final mode in modes) (seed: seed, mode: mode),
];

String seedTestName(SeedRun run) => 'seed ${run.seed} (${run.mode.name})';

Duration seedLimit(int steps) =>
    const Duration(minutes: 1) + const Duration(milliseconds: 500) * steps;

String repeatCommand(SeedRun run, {required int steps}) =>
    '$_command $_seedsOption ${run.seed} $_stepsOption $steps '
    '$_modeOption ${run.mode.name}';

SimulationSelection parseArguments(List<String> arguments) {
  final values = <String, String>{};
  for (var index = 0; index < arguments.length; index += 2) {
    final option = arguments[index];
    if (!const {_seedsOption, _stepsOption, _modeOption}.contains(option)) {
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
  final mode = values[_modeOption];
  return (
    seeds: seeds == null
        ? const SeedRange(1, 5)
        : _parseValue(_seedsOption, seeds, SeedRange.parse),
    steps: steps == null ? 100 : _parseValue(_stepsOption, steps, parseSteps),
    modes: mode == null
        ? SimulationMode.values
        : [_parseValue(_modeOption, mode, _parseMode)],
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
