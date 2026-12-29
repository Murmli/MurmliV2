import 'dart:math';

import '../random_step.dart';

const _stepsPerServerEvent = 12;

/// For each account. Together with the 26 notes of the devices of a user this
/// stays below the 50 of the server.
const _maxServerNotes = 10;

enum ServerEventKind {
  createNote,
  changeNoteTitle,
  changeNoteStyle,
  changeNotePinned,
  changeNoteTitleAndPinned,
  deleteNote,
}

/// The raw values of what the server writes at one step.
typedef RandomServerEvent = ({
  int occurrence,
  int kind,
  int target,
  int content,
  int user,
});

/// Draws every value for every step, used or not, so that the events of a seed
/// depend neither on the state of the run nor on its length. It has a sequence
/// of its own, which leaves everything else the seed draws as it is.
class RandomServerEventGenerator {
  RandomServerEventGenerator(int seed) : _random = Random(seed + 2 * rawValues);

  final Random _random;

  RandomServerEvent next() => (
    occurrence: _random.nextInt(rawValues),
    kind: _random.nextInt(rawValues),
    target: _random.nextInt(rawValues),
    content: _random.nextInt(rawValues),
    user: _random.nextInt(rawValues),
  );
}

/// Null leaves the server alone.
RandomServerEvent? pickServerEvent(RandomServerEvent drawn) =>
    drawn.occurrence % _stepsPerServerEvent == 0 ? drawn : null;

/// Null if the server can write nothing. The [createdNoteCount] also includes
/// deleted notes.
ServerEventKind? pickServerEventKind(
  int value, {
  required int createdNoteCount,
  required bool hasTarget,
}) {
  final possible = [
    for (final kind in ServerEventKind.values)
      if (kind == ServerEventKind.createNote
          ? createdNoteCount < _maxServerNotes
          : hasTarget)
        kind,
  ];
  return possible.isEmpty ? null : pickTarget(value, possible);
}
