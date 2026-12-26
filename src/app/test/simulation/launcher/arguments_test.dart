import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/arguments.dart';

void main() {
  group('parseArguments', () {
    for (final (arguments, seeds, steps, includesFixedFlow) in [
      (<String>[], '1-5', 100, true),
      (['--seeds', '17'], '17', 100, false),
      (['--seeds', '1-200'], '1-200', 100, false),
      (['--seeds', '7-7'], '7', 100, false),
      (['--steps', '1'], '1-5', 1, true),
      (['--steps', '400'], '1-5', 400, true),
      (['--steps', '30', '--seeds', '2-3'], '2-3', 30, false),
    ]) {
      test('$arguments selects seeds $seeds with $steps steps', () {
        final selection = parseArguments(arguments);

        expect('${selection.seeds}', seeds);
        expect(selection.steps, steps);
        expect(selection.includesFixedFlow, includesFixedFlow);
      });
    }

    for (final (arguments, named) in [
      (['--seeds', '5-1'], '--seeds 5-1'),
      (['--seeds', '0'], '--seeds 0'),
      (['--seeds', '0-3'], '--seeds 0-3'),
      (['--seeds', '-3'], '--seeds -3'),
      (['--seeds', '1-'], '--seeds 1-'),
      (['--seeds', 'all'], '--seeds all'),
      (['--seeds', '99999999999999999999'], '--seeds 99999999999999999999'),
      (['--seeds'], '--seeds'),
      (['--seeds', '--steps', '5'], '--seeds'),
      (['--seeds', '1', '--seeds', '2'], '--seeds'),
      (['--steps', '0'], '--steps 0'),
      (['--steps', '401'], '--steps 401'),
      (['--steps', 'many'], '--steps many'),
      (['--steps'], '--steps'),
      (['--steps', '1', '--steps', '2'], '--steps'),
      (['--seeds=17'], '--seeds=17'),
      (['--foo'], '--foo'),
      (['17'], '17'),
    ]) {
      test('$arguments is rejected in one line that names $named', () {
        expect(
          () => parseArguments(arguments),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              allOf(contains(named), isNot(contains('\n'))),
            ),
          ),
        );
      });
    }
  });

  test('a seed range covers its first and its last seed', () {
    final range = SeedRange.parse('3-5');

    expect(range.numbers, [3, 4, 5]);
    expect(range.count, 3);
  });

  test('the limit of a seed grows with its steps', () {
    expect(seedLimit(100), const Duration(minutes: 1, seconds: 50));
  });
}
