import 'package:flutter_test/flutter_test.dart';

import '../../environment/request_hold.dart';
import '../random_step.dart';
import 'random_fault.dart';
import 'random_hold.dart';

void main() {
  List<RandomHold> draw(int seed, int count) {
    final generator = RandomHoldGenerator(seed);
    return [for (var index = 0; index < count; index++) generator.next()];
  }

  test('a longer run of a seed starts with the holds of a shorter one', () {
    expect(draw(17, 400).take(100), draw(17, 100));
  });

  test('the holds of a seed follow neither its faults nor another seed', () {
    final faults = RandomFaultGenerator(17);

    expect(draw(17, 100), isNot(draw(18, 100)));
    expect([
      for (final hold in draw(17, 100)) hold.occurrence,
    ], isNot([for (var index = 0; index < 100; index++) faults.next().fault]));
  });

  test('half of the rounds run through and the others share the points '
      'evenly', () {
    const count = 10000;
    final occurrences = <HoldPoint?, int>{};
    for (final drawn in draw(17, count)) {
      occurrences.update(
        pickHold(drawn),
        (occurrence) => occurrence + 1,
        ifAbsent: () => 1,
      );
    }

    expect(occurrences[null], closeTo(count / 2, count * 0.02));
    for (final point in HoldPoint.values) {
      expect(
        occurrences[point],
        closeTo(count / 4, count * 0.02),
        reason: point.name,
      );
    }
  });

  test('changes to notes count as writes during a held round', () {
    for (final action in [
      RandomAction.createNote,
      RandomAction.changeNoteTitle,
      RandomAction.changeNoteStyle,
      RandomAction.deleteNote,
    ]) {
      expect(heldRoundActionOf(action), HeldRoundAction.write);
    }
  });

  test('actions that neither write nor sync wait for the end of the '
      'round', () {
    for (final action in [RandomAction.openList, RandomAction.goOffline]) {
      expect(heldRoundActionOf(action), HeldRoundAction.none);
    }
  });
}
