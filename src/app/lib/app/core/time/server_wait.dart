import 'package:clock/clock.dart';

class ServerWait {
  ServerWait(this._clock);

  final Clock _clock;
  DateTime? _until;

  void start(Duration delay) => _until = _clock.now().add(delay);

  void clear() => _until = null;

  Duration? remaining() {
    final until = _until;
    if (until == null) {
      return null;
    }
    final remaining = until.difference(_clock.now());
    if (remaining <= Duration.zero) {
      _until = null;
      return null;
    }
    return remaining;
  }
}
