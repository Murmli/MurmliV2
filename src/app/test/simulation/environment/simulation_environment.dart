import 'dart:io';

import 'package:app/app/core/sync/protocol/sync_request.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';
import 'package:dio/dio.dart';

import '../../../tool/sync_simulation/environment.dart';
import '../recording/account_access/account_access_history.dart';

const _snapshotPath = '/snapshots/simulation';

typedef ServerWriteAnswer = ({
  SyncResultStatus status,
  String? reason,
  String? cause,
});

class SimulationEnvironment {
  SimulationEnvironment({required this.apiUrls, required this.controlUrl});

  factory SimulationEnvironment.fromPlatform() {
    final urls = readSimulationUrls(
      apiUrls: requireVariable(apiUrlsVariable),
      controlUrl: requireVariable(controlUrlVariable),
    );
    return SimulationEnvironment(
      apiUrls: urls.apiUrls,
      controlUrl: urls.controlUrl,
    );
  }

  final List<Uri> apiUrls;
  final Uri controlUrl;
  late final _control = Dio(BaseOptions(baseUrl: controlUrl.toString()));

  /// The clock of the server stands still, unless the control app moves it.
  Future<DateTime> readServerTime() async {
    final response = await _control.get<Object?>('/environment');
    return _serverTimeOf(response.data);
  }

  Future<DateTime> advanceClock(Duration duration) =>
      _changeClock({'advanceMilliseconds': duration.inMilliseconds});

  Future<DateTime> setClock(DateTime time) =>
      _changeClock({'setUnixMilliseconds': time.millisecondsSinceEpoch});

  Future<DateTime> _changeClock(Map<String, int> change) async {
    final response = await _control.post<Object?>('/clock', data: change);
    return _serverTimeOf(response.data);
  }

  Future<String> issueToken(String subject) async {
    final response = await _control.post<Object?>(
      '/tokens',
      data: {'subject': subject},
    );
    return switch (response.data) {
      {'token': final String token} => token,
      _ => throw const FormatException('The response carries no token.'),
    };
  }

  /// The server also answers 204 when its cleanup failed or was skipped.
  Future<void> cleanUp() => _command('/cleanup');

  /// Replaces the snapshot before. Cuts every connection to the database, so no
  /// request may be open.
  Future<void> takeSnapshot() => _command(_snapshotPath);

  /// Brings the whole database back and gives it a new identity, but leaves the
  /// clock. No request may be open.
  Future<void> restoreSnapshot() => _command('$_snapshotPath/restore');

  /// The server has to know the account of the [subject] already. No restore
  /// takes the rights back.
  Future<void> setAccountAccess(String subject, AccountAccess access) =>
      _command(
        '/account-access',
        body: {
          'subject': subject,
          'mayWrite': access.mayWrite,
          'mayShare': access.mayShare,
          'mayTakeOverOwnership': access.mayTakeOverOwnership,
        },
      );

  Future<void> _command(String path, {Map<String, Object>? body}) =>
      _control.post<Object?>(
        path,
        data: body,
        options: Options(validateStatus: (status) => status == 204),
      );

  /// Lets the server write for the account of [subject]. It uses its own clock
  /// and command id instead of those of [command].
  Future<ServerWriteAnswer> writeOnServer({
    required String subject,
    required SyncRequestCommand command,
  }) async {
    final response = await _control.post<Object?>(
      '/server-writes',
      data: {
        'subject': subject,
        'command': {
          'kind': command.kind,
          'scopeId': command.scopeId,
          'dataType': command.dataType,
          'recordId': command.recordId,
          'fields': ?command.fields,
        },
      },
      options: Options(validateStatus: (status) => status == 200),
    );
    return switch (response.data) {
      {
        'status': final String status,
        'reason': final String? reason,
        'cause': final String? cause,
      } =>
        (
          status: SyncResultStatus.values.byName(status),
          reason: reason,
          cause: cause,
        ),
      _ => throw const FormatException('The response carries no result.'),
    };
  }
}

DateTime _serverTimeOf(Object? body) => switch (body) {
  {'serverTime': final int milliseconds} => DateTime.fromMillisecondsSinceEpoch(
    milliseconds,
    isUtc: true,
  ),
  _ => throw const FormatException('The response carries no server time.'),
};

String requireVariable(String name) =>
    Platform.environment[name] ??
    (throw StateError(
      '$name is not set. Run the simulation with '
      'fvm dart run tool/sync_simulation.dart.',
    ));
