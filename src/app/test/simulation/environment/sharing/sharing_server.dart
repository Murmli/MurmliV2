import 'dart:convert';
import 'dart:io';

import '../../../helpers/authentication.dart';
import '../../checks/recorded_exchanges.dart';
import '../../device/simulated_device.dart';
import '../../simulated_device_setup.dart';
import '../loopback_guard.dart';

typedef ReceivedRequest = ({String method, String path, String? operationId});

/// Answers one device that is a member of the list `list` until it leaves.
class SharingServer {
  static const listId = 'list';
  static final secret = 'x' * 43;

  final commands = CommandServer();

  /// Without the requests for a preview or the open invitations.
  final changes = <ReceivedRequest>[];
  final pathsByInstance = <List<String>>[];
  final _openInvitationIds = <String>[];

  /// Replaces every answer to a change.
  ServedAnswer? replacement;
  var _createdCount = 0;
  var _isMember = true;

  /// How long a sync takes at least.
  var syncDelay = Duration.zero;

  Future<HttpServer> serve() {
    final paths = <String>[];
    pathsByInstance.add(paths);
    return serveOnLoopback(
      (path, body) =>
          path == '/v1/sync' ? _answerSync(body) : jsonEncode(_account),
      answerSharing: (request, body) {
        paths.add(request.uri.path);
        return _answer(request, body);
      },
    );
  }

  static const _account = {
    'id': accountId,
    'displayName': 'Murmli',
    'displayNameConfirmed': true,
  };

  Json get _syncState => {
    'scopes': [
      personalBlock(),
      if (_isMember)
        listBlock(listId, records: [listRecord(listId)], fullState: true),
    ],
    'removedScopes': [
      if (!_isMember) {'scopeId': listId, 'removedByOwnAccount': true},
    ],
  };

  Future<String> _answerSync(String body) async {
    await Future<void>.delayed(syncDelay);
    return jsonEncode({
      ...jsonDecode(commands.process(body)) as Json,
      ..._syncState,
    });
  }

  ServedAnswer? _answer(HttpRequest request, String body) {
    final path = request.uri.path;
    if (!path.startsWith('/v1/scopes/') &&
        !path.startsWith('/v1/invitations/') &&
        path != '/v1/users/me/display-name') {
      return null;
    }
    if (request.method == 'GET') {
      return _json({
        'invitations': [
          for (final id in _openInvitationIds)
            {'invitationId': id, 'expiresAt': _expiresAt},
        ],
        'serverTime': simulationStart.millisecondsSinceEpoch,
      });
    }
    if (path == '/v1/invitations/preview') {
      return _json({
        'kind': 'shoppingList',
        'label': 'Einkauf',
        'ownerName': 'Murmli',
        'isMember': false,
      });
    }
    changes.add((
      method: request.method,
      path: path,
      operationId: request.headers.value('Murmli-Operation-Id'),
    ));
    if (replacement case final replacement?) {
      return replacement;
    }
    if (path.endsWith('/leave')) {
      _isMember = false;
    }
    if (path.endsWith('/join')) {
      _isMember = true;
      return _json({'scopeId': listId});
    }
    if (path.endsWith('/display-name')) {
      return _json(_account);
    }
    if (path.endsWith('/invitations')) {
      final id = 'invitation-${++_createdCount}';
      _openInvitationIds.add(id);
      return _json({
        'invitationId': id,
        'link': 'https://invite.test/invite#$secret',
        'expiresAt': _expiresAt,
      });
    }
    if (request.uri.pathSegments case [..., 'invitations', final id]) {
      _openInvitationIds.remove(id);
    }
    return (statusCode: HttpStatus.noContent, body: '');
  }

  static final _expiresAt = simulationStart
      .add(const Duration(days: 1))
      .millisecondsSinceEpoch;

  ServedAnswer _json(Json body) =>
      (statusCode: HttpStatus.ok, body: jsonEncode(body));
}

/// A device that has the list after its first sync.
Future<SimulatedDevice> bootMember(
  SharingServer server, {
  required LoopbackGuard guard,
  int instanceCount = 1,
}) async {
  final device = await bootDevice(
    guard: guard,
    apiUrls: [
      for (var index = 0; index < instanceCount; index++)
        addressOf(await server.serve()),
    ],
  );
  await device.signIn(signInEmail);
  await device.synchronize();
  return device;
}

ServedAnswer problemOf(String type, {int statusCode = 409}) => (
  statusCode: statusCode,
  body: jsonEncode({'type': 'tag:murmli.de,2026:$type', 'status': statusCode}),
);
