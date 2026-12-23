import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';

import '../../../tool/sync_simulation/environment.dart';

/// Sends the requests of the app to its API to [_target] on this machine and
/// refuses every other request. The origin the app sees stays unchanged,
/// because its interceptors compare it.
class RedirectingApiAdapter implements HttpClientAdapter {
  RedirectingApiAdapter({required Uri origin, required this._target})
    : _origin = origin.origin;

  final String _origin;
  final Uri _target;
  final _inner = IOHttpClientAdapter();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    if (options.uri.origin != _origin) {
      throw StateError('Refused request to a foreign address: ${options.uri}');
    }
    final redirected = options.copyWith(baseUrl: _target.toString());
    if (!isLoopback(redirected.uri.host)) {
      throw StateError('Refused request to another machine: ${redirected.uri}');
    }
    return _inner.fetch(redirected, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) => _inner.close(force: force);
}
