import 'dart:io';

import 'package:dio/dio.dart';

import '../../../tool/sync_simulation/environment.dart';

class SimulationEnvironment {
  SimulationEnvironment({required this.apiUrls, required this.controlUrl});

  factory SimulationEnvironment.fromPlatform() {
    final urls = readSimulationUrls(
      apiUrls: _variable(apiUrlsVariable),
      controlUrl: _variable(controlUrlVariable),
    );
    return SimulationEnvironment(
      apiUrls: urls.apiUrls,
      controlUrl: urls.controlUrl,
    );
  }

  final List<Uri> apiUrls;
  final Uri controlUrl;
  late final _control = Dio(BaseOptions(baseUrl: controlUrl.toString()));

  /// The clock of the server stands still, unless the control app moves it.
  Future<DateTime> readServerTime() async {
    final response = await _control.get<Object?>('/environment');
    return _serverTimeOf(response.data);
  }

  Future<DateTime> advanceClock(Duration duration) async {
    final response = await _control.post<Object?>(
      '/clock',
      data: {'advanceMilliseconds': duration.inMilliseconds},
    );
    return _serverTimeOf(response.data);
  }

  Future<String> issueToken(String subject) async {
    final response = await _control.post<Object?>(
      '/tokens',
      data: {'subject': subject},
    );
    return switch (response.data) {
      {'token': final String token} => token,
      _ => throw const FormatException('The response carries no token.'),
    };
  }
}

DateTime _serverTimeOf(Object? body) => switch (body) {
  {'serverTime': final int milliseconds} => DateTime.fromMillisecondsSinceEpoch(
    milliseconds,
    isUtc: true,
  ),
  _ => throw const FormatException('The response carries no server time.'),
};

String _variable(String name) =>
    Platform.environment[name] ??
    (throw StateError(
      '$name is not set. Run the simulation with '
      'fvm dart run tool/sync_simulation.dart.',
    ));
