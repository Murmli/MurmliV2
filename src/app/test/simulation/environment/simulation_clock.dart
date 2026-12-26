import 'simulation_environment.dart';

class SimulationClock {
  SimulationClock(this._environment, {required this._now});

  final SimulationEnvironment _environment;
  DateTime _now;

  DateTime get now => _now;

  Future<void> advance(Duration duration) async {
    _now = await _environment.advanceClock(duration);
  }

  Future<void> moveTo(DateTime time) async {
    _now = await _environment.setClock(time);
  }
}
