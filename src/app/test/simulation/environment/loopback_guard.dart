import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../tool/sync_simulation/environment.dart';

/// The addresses outside this machine that a run tried to reach. The app turns
/// a refusal into an ordinary failed request, so the run has to ask here.
class LoopbackGuard {
  final violations = <Uri>[];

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

  void throwIfViolated() {
    if (violations.isNotEmpty) {
      fail(
        'The simulation tried to reach an address outside this machine: '
        '${violations.join(', ')}',
      );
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

/// Sends the requests of the app to its API to [_target] on this machine and
/// refuses every other request. The origin the app sees stays unchanged,
/// because its interceptors compare it.
class RedirectingApiAdapter implements HttpClientAdapter {
  RedirectingApiAdapter({
    required Uri origin,
    required this._target,
    required this._guard,
  }) : _origin = origin.origin;

  final String _origin;
  final Uri _target;
  final LoopbackGuard _guard;
  final _inner = IOHttpClientAdapter();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    if (options.uri.origin != _origin) {
      _guard.refuse(options.uri);
    }
    final redirected = options.copyWith(baseUrl: _target.toString());
    if (!isLoopback(redirected.uri.host)) {
      _guard.refuse(redirected.uri);
    }
    return _inner.fetch(redirected, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}
