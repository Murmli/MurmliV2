import 'package:flutter_test/flutter_test.dart';

import 'random_clock.dart';

void main() {
  RandomClockGenerator generatorOf(int seed) =>
      RandomClockGenerator(seed, deviceCount: 3);

  List<RandomClockChange> draw(int seed, int count) {
    final generator = generatorOf(seed);
    return [for (var index = 0; index < count; index++) generator.next()];
  }

  test('a longer run of a seed starts with the changes of a shorter one', () {
    expect(draw(17, 400).take(100), draw(17, 100));
  });

  test('a seed keeps the clocks it had in earlier versions', () {
    final generator = generatorOf(17);

    expect(generator.startOffsets, [
      ClockOffset.fourSecondsAhead,
      ClockOffset.exact,
      ClockOffset.fiveHoursBehind,
    ]);
    expect(generator.changesClocks, isFalse);
    expect(
      [generator.next(), generator.next()],
      [
        (occurrence: 2836841126, offset: 1893453560),
        (occurrence: 3416737221, offset: 3336695815),
      ],
    );
  });

  test('two seeds draw different changes', () {
    expect(draw(17, 100), isNot(draw(18, 100)));
  });

  test('one run in four changes clocks', () {
    const count = 4000;
    final changing = [
      for (var seed = 1; seed <= count; seed++)
        if (generatorOf(seed).changesClocks) seed,
    ];

    expect(changing.length, closeTo(count / 4, count * 0.03));
  });

  test('the devices start with every offset equally often', () {
    const count = 7000;
    for (var device = 0; device < 3; device++) {
      final occurrences = {for (final offset in ClockOffset.values) offset: 0};
      for (var seed = 1; seed <= count; seed++) {
        occurrences.update(
          generatorOf(seed).startOffsets[device],
          (occurrence) => occurrence + 1,
        );
      }

      for (final MapEntry(key: offset, value: occurrence)
          in occurrences.entries) {
        expect(
          occurrence,
          closeTo(count / ClockOffset.values.length, count * 0.02),
          reason: 'device $device, ${offset.name}',
        );
      }
    }
  });

  test('one step in twenty changes the clock, evenly to every offset except '
      'the current one', () {
    const count = 60000;
    const current = ClockOffset.fiveHoursAhead;
    final occurrences = <ClockOffset?, int>{};
    for (final drawn in draw(17, count)) {
      occurrences.update(
        pickClockChange(drawn, current: current.duration),
        (occurrence) => occurrence + 1,
        ifAbsent: () => 1,
      );
    }

    expect(occurrences[null], closeTo(count * 19 / 20, count * 0.005));
    expect(occurrences, isNot(contains(current)));
    for (final offset in ClockOffset.values) {
      if (offset != current) {
        expect(
          occurrences[offset],
          closeTo(count / 20 / 6, count * 0.002),
          reason: offset.name,
        );
      }
    }
  });
}
