import '../device_observation.dart';

const _unreadableResponseProblem =
    'problem Received an unreadable sync response';

/// The app reports every truncated answer as unreadable and nothing else.
List<String> checkProblems(DeviceObservation device) {
  final unreadableCount = device.problems
      .where((problem) => problem == _unreadableResponseProblem)
      .length;
  return [
    for (final problem in device.problems)
      if (problem != _unreadableResponseProblem)
        'reported problems: ${device.name}: $problem',
    if (unreadableCount != device.truncatedAnswerCount)
      'reported problems: ${device.name}: $unreadableCount unreadable '
          'responses instead of ${device.truncatedAnswerCount}',
  ];
}
