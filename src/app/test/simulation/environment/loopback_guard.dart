import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/environment.dart';

/// The addresses outside this machine that a run tried to reach. The app turns
/// a refusal into an ordinary failed request, so the run has to ask here. The
/// same holds for an exchange that could not be recorded.
class LoopbackGuard {
  final violations = <Uri>[];
  (StateError, StackTrace)? _recordingFailure;

  bool get hasRecordingFailure => _recordingFailure != null;

  Never refuse(Uri address) {
    // Without the query, so no value of a request reaches the output.
    final recorded = Uri(
      scheme: address.scheme,
      host: address.host,
      port: address.port,
      path: address.path,
    );
    violations.add(recorded);
    throw StateError('Foreign address $recorded');
  }

  void keepRecordingFailure(StateError error, StackTrace stackTrace) =>
      _recordingFailure ??= (error, stackTrace);

  void throwIfViolated() {
    if (violations.isNotEmpty) {
      fail(
        'The simulation tried to reach an address outside this machine: '
        '${violations.join(', ')}',
      );
    }
    if (_recordingFailure case (final error, final stackTrace)) {
      Error.throwWithStackTrace(error, stackTrace);
    }
  }
}

/// Refuses foreign hosts in every [HttpClient], also one that bypasses the
/// adapters of the simulation. A proxy would carry a request past this check.
class LoopbackOnlyHttpOverrides extends HttpOverrides {
  LoopbackOnlyHttpOverrides(this._guard);

  final LoopbackGuard _guard;

  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..findProxy = ((_) => 'DIRECT')
        ..connectionFactory = (uri, proxyHost, proxyPort) {
          if (!isLoopback(uri.host)) {
            _guard.refuse(uri);
          }
          return Socket.startConnect(uri.host, uri.port);
        };
}
