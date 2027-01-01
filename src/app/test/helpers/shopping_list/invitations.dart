import 'dart:async';

import 'package:app/app/core/account_status/account_status.dart';
import 'package:app/app/core/api/problems/api_failure_reader.dart';
import 'package:app/app/core/lifecycle/app_foreground_provider.dart';
import 'package:app/app/features/shopping_list/providers/sharing/pending_invitation_provider.dart';
import 'package:clock/clock.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../app/core/sync/sync_test_setup.dart';
import '../authentication.dart';

final invitationSecret = 'secret-of-anna-${'x' * 28}';
final otherInvitationSecret = 'secret-of-berta-${'x' * 27}';
final invitationLink = 'https://dev.murmli.de/invite#$invitationSecret';
final otherInvitationLink =
    'https://dev.murmli.de/invite#$otherInvitationSecret';

const previewPath = '/v1/invitations/preview';
const joinPath = '/v1/invitations/join';

/// The sync scheduler starts no timers in the background.
final inBackground = appForegroundProvider.overrideWithBuild(
  (ref, notifier) => false,
);

ResponseBody invitationPreview({
  String kind = 'shoppingList',
  String listName = 'Wocheneinkauf',
  bool isMember = false,
}) => jsonResponse({
  'kind': kind,
  'label': listName,
  'ownerName': 'Anna',
  'isMember': isMember,
});

ResponseBody problem(
  int statusCode,
  String type, {
  Map<String, List<String>> headers = const {},
}) => jsonResponse(
  {'type': '$apiProblemTypePrefix$type'},
  statusCode: statusCode,
  headers: headers,
);

/// The part of the API that sharing a list needs. Without
/// [scopes] the sync fails.
class FakeInvitationServer {
  Future<ResponseBody> Function(RequestOptions request) preview = (_) async =>
      invitationPreview();
  Future<ResponseBody> Function(RequestOptions request) join = (_) async =>
      jsonResponse({'scopeId': 'joined'});
  late Future<ResponseBody> Function(RequestOptions request) createInvitation =
      (_) async => _createInvitation();
  late Future<ResponseBody> Function(RequestOptions request) listInvitations = (
    _,
  ) async => _listInvitations();
  late Future<ResponseBody> Function(RequestOptions request) revokeInvitation =
      _revokeInvitation;
  late Future<ResponseBody> Function(RequestOptions request) leaveList = (
    request,
  ) async => _leaveList(_listIdOf(request));
  late Future<ResponseBody> Function(RequestOptions request) endSharing = (
    request,
  ) async => _endMemberships(_listIdOf(request), (_) => true);
  late Future<ResponseBody> Function(RequestOptions request) removeMember =
      (request) async => _endMemberships(
        _listIdOf(request),
        (memberId) => memberId == request.uri.pathSegments.last,
      );
  late Future<ResponseBody> Function(RequestOptions request) offerOwnership =
      (request) async => _setOffer(
        _listIdOf(request),
        (request.data as RequestBody)['memberId']! as String,
      );
  late Future<ResponseBody> Function(RequestOptions request)
  withdrawOwnershipOffer = (request) async =>
      _setOffer(_listIdOf(request), null);
  late Future<ResponseBody> Function(RequestOptions request)
  acceptOwnershipOffer = (request) async =>
      _acceptOwnership(_listIdOf(request));
  late Future<ResponseBody> Function(RequestOptions request)
  declineOwnershipOffer = (request) async =>
      _setOffer(_listIdOf(request), null);
  List<Object?>? scopes;
  List<Object?> removedScopes = const [];

  /// What every sync tells about the account, in the personal scope with the
  /// given id.
  ({String scopeId, AccountStatus status})? accountStatus;

  /// How long every sync asks the device to wait instead of answering.
  Duration? requestedWait;

  /// The status of every sent command.
  String commandStatus = 'applied';

  /// The end of every invitation by its id, also of expired ones, by [clock].
  final invitationEnds = <String, DateTime>{};
  final createdLinks = <String>[];
  Clock clock = const Clock();

  /// Keeps a sync round waiting for its answer.
  Completer<void>? syncGate;
  final requests = <RequestOptions>[];

  void connect(ProviderContainer container) =>
      recordAuthenticationRequests(container, respondFromApi: respond);

  Future<ResponseBody> respond(RequestOptions request) {
    requests.add(request);
    return switch ((request.method, request.uri.pathSegments)) {
      ('POST', ['v1', 'invitations', 'preview']) => preview(request),
      ('POST', ['v1', 'invitations', 'join']) => join(request),
      ('POST', ['v1', 'sync']) => _sync(request),
      ('POST', ['v1', 'scopes', _, 'invitations']) => createInvitation(request),
      ('GET', ['v1', 'scopes', _, 'invitations']) => listInvitations(request),
      ('DELETE', ['v1', 'scopes', _, 'invitations', _]) => revokeInvitation(
        request,
      ),
      ('POST', ['v1', 'scopes', _, 'leave']) => leaveList(request),
      ('POST', ['v1', 'scopes', _, 'end-sharing']) => endSharing(request),
      ('DELETE', ['v1', 'scopes', _, 'members', _]) => removeMember(request),
      ('PUT', ['v1', 'scopes', _, 'ownership-offer']) => offerOwnership(
        request,
      ),
      ('DELETE', ['v1', 'scopes', _, 'ownership-offer']) =>
        withdrawOwnershipOffer(request),
      ('POST', ['v1', 'scopes', _, 'ownership-offer', 'accept']) =>
        acceptOwnershipOffer(request),
      ('POST', ['v1', 'scopes', _, 'ownership-offer', 'decline']) =>
        declineOwnershipOffer(request),
      _ => Future.value(ResponseBody.fromString('', 503)),
    };
  }

  String _listIdOf(RequestOptions request) => request.uri.pathSegments[2];

  /// Takes the list from the account, with the given reason in the next sync.
  void takeList(String listId, {required bool removedByOwnAccount}) {
    scopes = [
      for (final scope in scopes!.cast<Map<String, Object?>>())
        if (scope['scopeId'] != listId) scope,
    ];
    removedScopes = [
      {'scopeId': listId, 'removedByOwnAccount': removedByOwnAccount},
    ];
  }

  ResponseBody _leaveList(String listId) {
    takeList(listId, removedByOwnAccount: true);
    return ResponseBody.fromString('', 204);
  }

  ResponseBody _endMemberships(
    String listId,
    bool Function(String memberId) isAffected,
  ) {
    invitationEnds.clear();
    return _changeMembers(
      listId,
      (member) =>
          member['isOwn']! as bool || !isAffected(member['memberId']! as String)
          ? member
          : null,
    );
  }

  ResponseBody _setOffer(String listId, String? memberId) => _changeMembers(
    listId,
    (member) => {...member, 'ownershipOffered': member['memberId'] == memberId},
  );

  ResponseBody _acceptOwnership(String listId) {
    invitationEnds.clear();
    return _changeMembers(
      listId,
      (member) => {
        ...member,
        'role': member['isOwn']! as bool ? 'owner' : 'member',
        'ownershipOffered': false,
      },
    );
  }

  /// Without a result of [change] the member is gone.
  ResponseBody _changeMembers(
    String listId,
    Map<String, Object?>? Function(Map<String, Object?> member) change,
  ) {
    scopes = [
      for (final scope in scopes!.cast<Map<String, Object?>>())
        if (scope['scopeId'] != listId)
          scope
        else
          {
            ...scope,
            'members': [
              for (final member
                  in (scope['members']! as List<Object?>)
                      .cast<Map<String, Object?>>())
                ?change(member),
            ],
          },
    ];
    return ResponseBody.fromString('', 204);
  }

  int countOf(String path, {String method = 'POST'}) => requests
      .where((request) => request.method == method && request.uri.path == path)
      .length;

  ResponseBody _createInvitation() {
    final number = createdLinks.length + 1;
    final secret = 'secret-of-invitation-$number'.padRight(43, 'x');
    final link = 'https://dev.murmli.de/invite#$secret';
    createdLinks.add(link);
    final expiresAt = clock.now().add(const Duration(hours: 1));
    invitationEnds['invitation-$number'] = expiresAt;
    return jsonResponse({
      'invitationId': 'invitation-$number',
      'link': link,
      'expiresAt': expiresAt.millisecondsSinceEpoch,
    });
  }

  ResponseBody _listInvitations() => jsonResponse({
    'invitations': [
      for (final MapEntry(key: id, value: expiresAt) in invitationEnds.entries)
        if (expiresAt.isAfter(clock.now()))
          {'invitationId': id, 'expiresAt': expiresAt.millisecondsSinceEpoch},
    ],
    'serverTime': clock.now().millisecondsSinceEpoch,
  });

  Future<ResponseBody> _revokeInvitation(RequestOptions request) async {
    invitationEnds.remove(request.uri.pathSegments.last);
    return ResponseBody.fromString('', 204);
  }

  List<Object?> get joinOperationIds => operationIdsOf(joinPath);

  List<Object?> operationIdsOf(String path) => [
    for (final request in requests)
      if (request.uri.path == path) request.headers['Murmli-Operation-Id'],
  ];

  Future<ResponseBody> _sync(RequestOptions request) async {
    await syncGate?.future;
    return switch (requestedWait) {
      null => _syncAnswer(request),
      final wait => problem(
        429,
        'rate-limited',
        headers: {
          'retry-after': ['${wait.inSeconds}'],
        },
      ),
    };
  }

  ResponseBody _syncAnswer(RequestOptions request) => switch (scopes) {
    null => ResponseBody.fromString('', 503),
    final scopes => jsonResponse({
      'results': [
        for (final commandId in sentCommandIds(request.data as RequestBody))
          commandResult(commandId, commandStatus),
      ],
      'scopes': [
        ...scopes,
        if (accountStatus case (:final scopeId, :final status))
          scopeBlock(
            scopeId,
            records: [
              {...accountStatusRecord(status), 'id': scopeId},
            ],
          ),
      ],
      'removedScopes': removedScopes,
      'coversAllScopes': false,
      'token': 'token-${requests.length}',
      'hasMore': false,
      'serverTime': DateTime.now().millisecondsSinceEpoch,
      'settings': const {
        'pollIntervalSeconds': 60,
        'maxCommandsPerRequest': 500,
        'maxRequestBytes': 1000000,
      },
    }),
  };
}

Future<void> receiveInvitation(
  WidgetTester tester,
  ProviderContainer container, [
  String? link,
]) async {
  container
      .read(pendingInvitationProvider.notifier)
      .receive(link ?? invitationLink);
  await settleJoining(tester);
}

/// Lets requests, the database and transitions finish. The progress indicator
/// never settles, and a request needs the time to advance without a frame.
Future<void> settleJoining(WidgetTester tester) async {
  for (var round = 0; round < 8; round++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await settleJoining(tester);
}

Future<void> scrollToAndTapText(WidgetTester tester, String text) async {
  await tester.ensureVisible(find.text(text));
  await tester.tap(find.text(text));
  await settleJoining(tester);
}
