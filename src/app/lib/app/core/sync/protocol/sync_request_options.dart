import 'package:dio/dio.dart';

import '../../api/api_client_provider.dart';

Options syncRequestOptions({
  required String? deviceId,
  required ResponseType responseType,
  String? contentType,
}) => Options(
  headers: {'Murmli-Device-Id': deviceId},
  contentType: contentType,
  responseType: responseType,
  // A 401 must reach the interceptors as an error so the access token can be
  // renewed.
  validateStatus: (status) => status != 401,
  extra: {unreportedFailureKey: true},
);
