import '../../recording/token_state.dart';

typedef _VersionLine = ({
  String deviceName,
  int databaseIdentityHash,
  String scopeId,
  int epoch,
});

/// No device receives an older state of a scope than it already has.
class VersionRule {
  final _latestVersions = <_VersionLine, int>{};

  /// Has to see the received answers of each device in their order.
  List<String> check(String deviceName, TokenState tokenState) {
    final failures = <String>[];
    for (final MapEntry(key: scopeId, value: (:epoch, :version))
        in tokenState.scopeVersions.entries) {
      final line = (
        deviceName: deviceName,
        databaseIdentityHash: tokenState.databaseIdentityHash,
        scopeId: scopeId,
        epoch: epoch,
      );
      final latest = _latestVersions[line];
      if (latest != null && version < latest) {
        failures.add(
          'versions: $deviceName: the scope $scopeId went back from version '
          '$latest to $version',
        );
      }
      _latestVersions[line] = version;
    }
    return failures;
  }
}
