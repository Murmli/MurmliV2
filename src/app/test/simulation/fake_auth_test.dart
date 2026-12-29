import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/authentication.dart';
import 'environment/accounts/fake_auth.dart';
import 'environment/loopback_guard.dart';

final _origin = Uri.parse('http://127.0.0.1:1');

void main() {
  group('FakeAuth', () {
    late FakeAuth auth;

    setUp(() {
      auth = FakeAuth(
        origin: _origin,
        issueToken: (subject) async => 'token of $subject',
        guard: LoopbackGuard(),
      );
    });

    Future<ResponseBody> send(String path, {Object? data, String? session}) =>
        auth.fetch(
          RequestOptions(
            baseUrl: _origin.toString(),
            path: path,
            data: data,
            headers: {if (session != null) 'Authorization': 'Bearer $session'},
          ),
          null,
          null,
        );

    Future<String> signIn({String email = signInEmail}) async {
      final response = await send(
        emailSignInPath,
        data: {'email': email, 'password': signInPassword},
      );
      return response.headers['set-auth-token']!.single;
    }

    Future<int> requestToken(String session) async =>
        (await send(tokenPath, session: session)).statusCode;

    test(
      'a signed-out session gets 401, another session of the user 200',
      () async {
        final signedOut = await signIn();
        final kept = await signIn();

        await send(signOutPath, session: signedOut);

        expect(await requestToken(signedOut), 401);
        expect(await requestToken(kept), 200);
      },
    );

    test(
      'every session of a deleted user gets 401, another user 200',
      () async {
        final first = await signIn();
        final second = await signIn();
        final other = await signIn(email: 'other@example.test');

        auth.endSessionsOf(signInEmail.split('@').first);

        expect(await requestToken(first), 401);
        expect(await requestToken(second), 401);
        expect(await requestToken(other), 200);
      },
    );

    test('a session auth never issued gets 401', () async {
      await signIn();

      expect(await requestToken('simulation-session-unknown'), 401);
    });
  });
}
