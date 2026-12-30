import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../helpers/authentication.dart';
import '../loopback_guard.dart';
import '../network/network_answers.dart';

/// Answers the requests of the app to `auth`, with tokens the environment
/// accepts.
class FakeAuth implements HttpClientAdapter {
  FakeAuth({
    required Uri origin,
    required this._issueToken,
    required this._guard,
  }) : _origin = origin.origin;

  final String _origin;
  final Future<String> Function(String subject) _issueToken;
  final LoopbackGuard _guard;
  final _subjectsBySession = <String, String>{};
  final _random = Random.secure();
  var _refusedTokenRequestCount = 0;

  int get refusedTokenRequestCount => _refusedTokenRequestCount;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (!_isAddressedBy(options)) {
      _guard.refuse(options.uri);
    }
    return switch (options.uri.path) {
      emailSignInPath => _signIn(options.data),
      tokenPath => await _token(_sessionOf(options)),
      signOutPath => _signOut(_sessionOf(options)),
      _ => ResponseBody.fromString('', 404),
    };
  }

  /// What auth does when the server deletes the account.
  void endSessionsOf(String subject) =>
      _subjectsBySession.removeWhere((_, owner) => owner == subject);

  @override
  void close({bool force = false}) {}

  bool _isAddressedBy(RequestOptions options) => options.uri.origin == _origin;

  ResponseBody _signIn(Object? data) {
    if (data case {'email': final String email}) {
      final session = 'simulation-session-${_randomHex()}';
      _subjectsBySession[session] = email.split('@').first;
      return jsonResponse(
        {'redirect': false},
        headers: {
          'set-auth-token': [session],
        },
      );
    }
    return ResponseBody.fromString('', 400);
  }

  Future<ResponseBody> _token(String? session) async {
    final subject = _subjectsBySession[session];
    if (subject == null) {
      _refusedTokenRequestCount++;
      return ResponseBody.fromString('', 401);
    }
    return jsonResponse({'token': await _issueToken(subject)});
  }

  ResponseBody _signOut(String? session) {
    _subjectsBySession.remove(session);
    return jsonResponse({'success': true});
  }

  String? _sessionOf(RequestOptions options) =>
      switch (options.headers['Authorization']) {
        final String header when header.startsWith('Bearer ') =>
          header.substring('Bearer '.length),
        _ => null,
      };

  String _randomHex() => [
    for (var index = 0; index < 16; index++)
      _random.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

/// The way of one device to the [FakeAuth] all devices share.
class DeviceAuthAdapter implements HttpClientAdapter {
  DeviceAuthAdapter({required this._auth, required this._isOffline});

  final FakeAuth _auth;
  final bool Function() _isOffline;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    // A foreign address passes, because auth reports it.
    if (_isOffline() && _auth._isAddressedBy(options)) {
      throw offlineRefusal(options);
    }
    return _auth.fetch(options, requestStream, cancelFuture);
  }

  @override
  void close({bool force = false}) {}
}
