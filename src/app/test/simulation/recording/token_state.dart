import 'dart:convert';
import 'dart:typed_data';

const _format = 1;
const _idLength = 16;
const _headerLength = 1 + _idLength;
const _scopeLength = _idLength + 4 + 8;

typedef ScopeVersion = ({int epoch, int version});

/// What a token says about the state it stands for. It does not keep the token
/// itself.
class TokenState {
  const TokenState({
    required this.databaseIdentityHash,
    required this.scopeVersions,
  });

  factory TokenState.decode(String token) {
    final bytes = base64Url.decode(base64Url.normalize(token));
    if (bytes.length < _headerLength ||
        (bytes.length - _headerLength) % _scopeLength != 0 ||
        bytes.first != _format) {
      throw const FormatException('The token has an unknown layout.');
    }
    final data = ByteData.sublistView(bytes);
    return TokenState(
      databaseIdentityHash: Object.hashAll(bytes.sublist(1, _headerLength)),
      scopeVersions: {
        for (
          var start = _headerLength;
          start < bytes.length;
          start += _scopeLength
        )
          _uuidOf(bytes.sublist(start, start + _idLength)): (
            epoch: data.getInt32(start + _idLength),
            version: data.getInt64(start + _idLength + 4),
          ),
      },
    );
  }

  final int databaseIdentityHash;

  /// By the id of the scope.
  final Map<String, ScopeVersion> scopeVersions;
}

String _uuidOf(Uint8List bytes) {
  final digits = [
    for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0'),
  ].join();
  return [
    digits.substring(0, 8),
    digits.substring(8, 12),
    digits.substring(12, 16),
    digits.substring(16, 20),
    digits.substring(20),
  ].join('-');
}
