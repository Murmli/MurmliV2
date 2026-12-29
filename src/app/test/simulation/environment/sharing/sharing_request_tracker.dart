import 'dart:async';

import 'package:dio/dio.dart';

import 'sharing_gate.dart';
import 'sharing_requests.dart';

const _endKey = 'simulatedSharingRequestEnd';

/// Tells the gate about a sharing request before any interceptor of the app
/// delays it on its way to the adapter.
class SharingRequestTracker extends Interceptor {
  SharingRequestTracker(this._gate);

  final SharingGate _gate;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (SharingRequests.covers(options)) {
      final end = Completer<void>();
      options.extra[_endKey] = end;
      unawaited(_gate.pass(end.future));
    }
    handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    _end(response.requestOptions);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _end(err.requestOptions);
    handler.next(err);
  }

  void _end(RequestOptions options) {
    if (options.extra[_endKey] case final Completer<void> end
        when !end.isCompleted) {
      end.complete();
    }
  }
}
