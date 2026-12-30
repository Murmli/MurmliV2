import 'dart:typed_data';

import 'package:dio/dio.dart';

typedef WholeAnswer = ({ResponseBody response, Uint8List bytes});

Future<Uint8List> readAll(Stream<Uint8List> stream) async {
  final bytes = BytesBuilder();
  await stream.forEach(bytes.add);
  return bytes.takeBytes();
}

DioException offlineRefusal(RequestOptions options) =>
    DioException.connectionError(
      requestOptions: options,
      reason: 'The simulated device is offline.',
    );

DioException connectionLost(RequestOptions options) =>
    DioException.connectionError(
      requestOptions: options,
      reason: 'The simulated network lost the connection.',
    );

ResponseBody htmlAnswer(int statusCode) => ResponseBody.fromString(
  '<html><body>$statusCode</body></html>',
  statusCode,
  headers: {
    Headers.contentTypeHeader: ['text/html'],
  },
);
