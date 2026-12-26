import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'token_state.dart';

const _databaseIdentity = [
  ...[1, 2, 3, 4, 5, 6, 7, 8],
  ...[9, 10, 11, 12, 13, 14, 15, 16],
];
const _scopes = [
  ...[0x0f, 0x5c, 0x6b, 0x4e, 0x2d, 0x7a, 0x4f, 0x0b],
  ...[0x8a, 0x51, 0x6a, 0x0d, 0x3f, 0x3e, 0x2c, 0x90],
  ...[0, 0, 1, 2],
  ...[0, 0, 0, 0, 0, 0, 1, 3],
  ...[0xaa, 0xbb, 0xcc, 0xdd, 0xee, 0xff, 0x40, 0x11],
  ...[0x80, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88],
  ...[0xff, 0xff, 0xff, 0xff],
  ...[0, 0, 0, 1, 0, 0, 0, 0],
];

String _encode(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

void main() {
  test('decode_TwoScopes_ReadsIdsEpochsAndVersionsBigEndian', () {
    final state = TokenState.decode(
      _encode([1, ..._databaseIdentity, ..._scopes]),
    );

    expect(state.scopeVersions, {
      '0f5c6b4e-2d7a-4f0b-8a51-6a0d3f3e2c90': (epoch: 258, version: 259),
      'aabbccdd-eeff-4011-8022-334455667788': (epoch: -1, version: 1 << 32),
    });
  });

  test('decode_DatabaseIdentity_TellsDatabasesApart', () {
    int hashOf(List<int> identity) =>
        TokenState.decode(_encode([1, ...identity])).databaseIdentityHash;

    expect(hashOf(_databaseIdentity), hashOf([..._databaseIdentity]));
    expect(
      hashOf(_databaseIdentity),
      isNot(hashOf([..._databaseIdentity.take(15), 99])),
    );
  });

  for (final (description, bytes) in [
    ('AnotherFormat', [2, ..._databaseIdentity]),
    ('HalfAScope', [1, ..._databaseIdentity, ..._scopes.take(14)]),
    ('NoIdentity', [1]),
  ]) {
    test('decode_${description}_Throws', () {
      expect(() => TokenState.decode(_encode(bytes)), throwsFormatException);
    });
  }
}
