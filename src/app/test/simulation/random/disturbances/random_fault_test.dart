import 'package:flutter_test/flutter_test.dart';

import '../../../../tool/sync_simulation/arguments.dart';
import '../../environment/network_fault.dart';
import 'random_fault.dart';

void main() {
  List<RandomFault> draw(int seed, int count) {
    final generator = RandomFaultGenerator(seed);
    return [for (var index = 0; index < count; index++) generator.next()];
  }

  test('a longer run of a seed starts with the faults of a shorter one', () {
    expect(draw(17, 400).take(100), draw(17, 100));
  });

  test('a seed keeps the faults it had in earlier versions', () {
    expect(draw(17, 2), [
      (fault: 1933686415, target: 2253577052),
      (fault: 202840955, target: 2902454074),
    ]);
  });

  test('two seeds draw different faults', () {
    expect(draw(17, 100), isNot(draw(18, 100)));
  });

  test(
    'the sequential mode keeps the faults it had before the others came',
    () {
      expect(faultsOf(SimulationMode.sequential), [
        NetworkFault.requestLost,
        NetworkFault.serverUnavailable,
        NetworkFault.retryAfter,
        NetworkFault.foreignBadRequest,
        NetworkFault.answerLost,
        NetworkFault.errorAfterProcessing,
        NetworkFault.answerTruncated,
        NetworkFault.commandFailed,
        NetworkFault.commandAccepted,
      ]);
    },
  );

  for (final mode in SimulationMode.values) {
    test('half of the rounds stay undisturbed and the others share the faults '
        'evenly (${mode.name})', () {
      const count = 18000;
      final possible = faultsOf(mode);
      final occurrences = <NetworkFault?, int>{};
      for (final drawn in draw(17, count)) {
        occurrences.update(
          pickFault(drawn, possible: possible)?.fault,
          (occurrence) => occurrence + 1,
          ifAbsent: () => 1,
        );
      }

      expect(occurrences[null], closeTo(count / 2, count * 0.02));
      for (final fault in possible) {
        expect(
          occurrences[fault],
          closeTo(count / 2 / possible.length, count * 0.01),
          reason: fault.name,
        );
      }
    });
  }
}
