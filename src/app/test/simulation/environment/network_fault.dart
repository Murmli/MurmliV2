const faultRetryAfter = Duration(seconds: 30);

/// What goes wrong with one sync request of a device.
enum NetworkFault {
  requestLost,
  serverUnavailable,
  retryAfter,
  foreignBadRequest,

  /// From here on the server processes the request.
  answerLost,
  errorAfterProcessing,
  answerTruncated,
  commandFailed,
  commandAccepted,
}

/// [target] selects the command of [NetworkFault.commandFailed].
typedef DrawnFault = ({NetworkFault fault, int target});

// The app parks a command that fails for the fifth time over a longer period.
const _maxInjectedFailures = 4;

/// The fault that waits for the next sync request of one device.
class ArmedFault {
  ArmedFault({required this._deviceName});

  final String _deviceName;
  DrawnFault? _armed;
  NetworkFault? _effective;
  final _injectedFailures = <String, int>{};
  var _truncatedAnswerCount = 0;

  int get truncatedAnswerCount => _truncatedAnswerCount;

  void arm(DrawnFault fault) => _armed = fault;

  DrawnFault? take() {
    final armed = _armed;
    _armed = null;
    return armed;
  }

  /// The index of the command the server does not get to see, along with every
  /// later one, or null if the request offers none.
  int? chooseCommand(DrawnFault drawn, List<String> commandIds) {
    if (commandIds.isEmpty) {
      return null;
    }
    if (drawn.fault == NetworkFault.commandAccepted) {
      return commandIds.length - 1;
    }
    final index = drawn.target % commandIds.length;
    final failures = _injectedFailures[commandIds[index]] ?? 0;
    return failures < _maxInjectedFailures ? index : null;
  }

  void confirm(NetworkFault fault) {
    _effective = fault;
    if (fault == NetworkFault.answerTruncated) {
      _truncatedAnswerCount++;
    }
  }

  void confirmFailureOf(String commandId) {
    confirm(NetworkFault.commandFailed);
    _injectedFailures.update(
      commandId,
      (count) => count + 1,
      ifAbsent: () => 1,
    );
  }

  /// Returns the fault that took effect in the round that just ended.
  NetworkFault? finishRound() {
    if (take() case final armed?) {
      throw StateError(
        '$_deviceName: no sync request of the round met the fault '
        '${armed.fault.name}',
      );
    }
    final effective = _effective;
    _effective = null;
    return effective;
  }
}
