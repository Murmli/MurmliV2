import 'package:app/app/core/sync/protocol/sync_request.dart';

import '../device_observation.dart';

const _unreadableResponseProblem =
    'problem Received an unreadable sync response';

/// The app reports every truncated answer as unreadable, every parked command
/// and nothing else.
List<String> checkProblems(DeviceObservation device) {
  final unreadableCount = device.problems
      .where((problem) => problem == _unreadableResponseProblem)
      .length;
  final missing = device.parkedCommands.map(_parkedCommandProblem).toList();
  final superfluous = [
    for (final problem in device.problems)
      if (problem != _unreadableResponseProblem && !missing.remove(problem))
        problem,
  ];
  return [
    for (final problem in superfluous)
      'reported problems: ${device.name}: $problem',
    for (final problem in missing)
      'reported problems: ${device.name}: missing $problem',
    if (unreadableCount != device.truncatedAnswerCount)
      'reported problems: ${device.name}: $unreadableCount unreadable '
          'responses instead of ${device.truncatedAnswerCount}',
  ];
}

String _parkedCommandProblem(SyncRequestCommand command) =>
    'problem Parked a sync command: ${command.dataType} ${command.kind} '
    '(failed repeatedly)';
