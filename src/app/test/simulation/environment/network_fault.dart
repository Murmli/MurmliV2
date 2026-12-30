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

  /// The device gives up while the server may still work on the request.
  requestAbandoned,
}

/// [target] selects the command of [NetworkFault.commandFailed].
typedef DrawnFault = ({NetworkFault fault, int target});

// The app parks a command that fails for the fifth time over a longer period,
// which only happens to a command whose limit was lifted.
const _maxInjectedFailures = 4;

/// The fault that waits for the next sync request of one device.
class ArmedFault {
  ArmedFault({required this._deviceName});

  final String _deviceName;
  RoundFault? _armed;
  final _injectedFailures = <String, int>{};
  final _unlimitedCommandIds = <String>{};
  var _truncatedAnswerCount = 0;

  int get truncatedAnswerCount => _truncatedAnswerCount;

  void liftLimitOf(String commandId) => _unlimitedCommandIds.add(commandId);

  RoundFault arm(DrawnFault drawn) => _armed = RoundFault._(this, drawn);

  RoundFault? take() {
    final armed = _armed;
    _armed = null;
    return armed;
  }
}

/// The fault of one round. An answer that comes after the round no longer
/// changes anything, neither here nor for the fault of a later round.
class RoundFault {
  RoundFault._(this._device, this.drawn);

  final ArmedFault _device;
  final DrawnFault drawn;
  NetworkFault? _effective;
  var _isFinished = false;

  /// The index of the command the server does not get to see, along with every
  /// later one, or null if the request offers none.
  int? chooseCommand(List<String> commandIds) {
    if (commandIds.isEmpty) {
      return null;
    }
    if (drawn.fault == NetworkFault.commandAccepted) {
      return commandIds.length - 1;
    }
    final index = drawn.target % commandIds.length;
    final commandId = commandIds[index];
    final failures = _device._injectedFailures[commandId] ?? 0;
    return failures < _maxInjectedFailures ||
            _device._unlimitedCommandIds.contains(commandId)
        ? index
        : null;
  }

  /// Has to run right before the app experiences the fault. [failedCommandId]
  /// belongs to [NetworkFault.commandFailed].
  void confirm({String? failedCommandId}) {
    if (_isFinished) {
      return;
    }
    _effective = drawn.fault;
    if (drawn.fault == NetworkFault.answerTruncated) {
      _device._truncatedAnswerCount++;
    }
    if (failedCommandId != null) {
      _device._injectedFailures.update(
        failedCommandId,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
  }

  /// Ends the round and returns the fault if it took effect.
  NetworkFault? finish() {
    final isUnmet = _device._armed == this;
    final effective = disarm();
    if (isUnmet) {
      throw StateError(
        '${_device._deviceName}: no sync request of the round met the fault '
        '${drawn.fault.name}',
      );
    }
    return effective;
  }

  /// Like [finish], after an operation that need not send a sync request.
  NetworkFault? disarm() {
    _isFinished = true;
    if (_device._armed == this) {
      _device._armed = null;
    }
    return _effective;
  }
}
