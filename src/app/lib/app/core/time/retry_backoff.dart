import 'dart:math';

const _steps = [
  Duration(seconds: 1),
  Duration(seconds: 2),
  Duration(seconds: 5),
  Duration(seconds: 10),
  Duration(seconds: 30),
  Duration(seconds: 60),
];

class RetryBackoff {
  RetryBackoff(this._random);

  final Random _random;
  var _consecutiveFailures = 0;

  // A random part of the step, so devices do not retry in lockstep after an
  // outage.
  Duration nextDelay() =>
      _steps[min(_consecutiveFailures++, _steps.length - 1)] *
      _random.nextDouble();

  void reset() => _consecutiveFailures = 0;
}
