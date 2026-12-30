import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:app/app/core/api/problems/api_failure_reader.dart';
import 'package:app/app/core/api/requests/send_api_request.dart';
import 'package:dio/dio.dart';

import '../../recording/membership/membership_operation.dart';
import '../../recording/order/event_span.dart';
import '../../recording/sync_book.dart';
import '../api_instances.dart';
import '../loopback_guard.dart';
import '../network/network_answers.dart';
import 'invitation_secrets.dart';
import 'sharing_gate.dart';

typedef _RequestState = ({int serverTime, Set<String> waitingCommandIds});

/// The way of one process to the endpoints of sharing. What changes something
/// there goes into the book, with the answer of the server even if a fault
/// keeps it from the app.
class SharingRequests {
  SharingRequests({
    required this._apiInstances,
    required this._guard,
    required this._deviceName,
    required this._userName,
    required this._book,
    required this._gate,
    required this._invitationSecrets,
    required this._readServerTime,
    required this._readWaitingCommandIds,
    required this._send,
  });

  final ApiInstances _apiInstances;
  final LoopbackGuard _guard;
  final String _deviceName;
  final String _userName;
  final SyncBook _book;
  final SharingGate _gate;
  final InvitationSecrets _invitationSecrets;
  final DateTime Function() _readServerTime;
  final Future<Set<String>> Function(String scopeId) _readWaitingCommandIds;
  final Future<WholeAnswer> Function(
    RequestOptions options,
    Uint8List? body,
    Uri target,
  )
  _send;

  static bool covers(RequestOptions options) =>
      switch (options.uri.pathSegments) {
        ['v1', 'scopes' || 'invitations', _, ...] => true,
        ['v1', 'users', 'me', 'display-name'] => true,
        _ => false,
      };

  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _gate.pass(_answer(options, requestStream, cancelFuture));

  Future<ResponseBody> _answer(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    var isCancelled = false;
    unawaited(cancelFuture?.then((_) => isCancelled = true));
    final body = requestStream == null ? null : await readAll(requestStream);
    if (_isReading(options)) {
      final answer = await _send(options, body, _apiInstances.nextForSharing());
      return answer.response;
    }
    final kind = _kindOf(options);

    Future<ResponseBody> exchange({required bool isLost}) async {
      final request = (
        serverTime: _readServerTime().millisecondsSinceEpoch,
        waitingCommandIds: switch (_scopeIdIn(options)) {
          final scopeId? => await _readWaitingCommandIds(scopeId),
          null => const <String>{},
        },
      );
      final begin = _book.takeTick();
      final answer = await _send(
        options,
        body,
        kind == MembershipOperationKind.changeDisplayName
            ? _apiInstances.first
            : _apiInstances.nextForSharing(),
      );
      _record(
        kind,
        options,
        request,
        answer,
        isReceived: !isLost && !isCancelled,
        span: EventSpan(begin, _book.takeTick()),
      );
      return answer.response;
    }

    final fault = kind == MembershipOperationKind.changeDisplayName
        ? null
        : _gate.takeFault();
    switch (fault) {
      case null:
        return exchange(isLost: false);
      case SharingFault.requestLost:
        throw connectionLost(options);
      case SharingFault.serverUnavailable:
        return htmlAnswer(HttpStatus.badGateway);
      case SharingFault.answerLost:
        await exchange(isLost: true);
        throw connectionLost(options);
      case SharingFault.errorAfterProcessing:
        await exchange(isLost: true);
        return ResponseBody.fromString('', HttpStatus.internalServerError);
    }
  }

  bool _isReading(RequestOptions options) =>
      options.method == 'GET' || options.uri.path == '/v1/invitations/preview';

  MembershipOperationKind _kindOf(RequestOptions options) {
    final RequestOptions(:method, :uri) = options;
    final kind = switch ((method, uri.pathSegments.sublist(1))) {
      ('PUT', ['users', ...]) => MembershipOperationKind.changeDisplayName,
      ('POST', ['invitations', 'join']) => MembershipOperationKind.join,
      ('POST', ['scopes', _, 'invitations']) =>
        MembershipOperationKind.createInvitation,
      ('DELETE', ['scopes', _, 'invitations', _]) =>
        MembershipOperationKind.revokeInvitation,
      ('DELETE', ['scopes', _, 'members', _]) =>
        MembershipOperationKind.removeMember,
      ('POST', ['scopes', _, 'leave']) => MembershipOperationKind.leave,
      ('POST', ['scopes', _, 'end-sharing']) =>
        MembershipOperationKind.endSharing,
      ('PUT', ['scopes', _, 'ownership-offer']) =>
        MembershipOperationKind.offerOwnership,
      ('DELETE', ['scopes', _, 'ownership-offer']) =>
        MembershipOperationKind.withdrawOwnershipOffer,
      ('POST', ['scopes', _, 'ownership-offer', 'accept']) =>
        MembershipOperationKind.acceptOwnershipOffer,
      ('POST', ['scopes', _, 'ownership-offer', 'decline']) =>
        MembershipOperationKind.declineOwnershipOffer,
      _ => null,
    };
    if (kind == null) {
      final error = StateError(
        '$_deviceName: $method ${uri.path} is no known operation',
      );
      _guard.keepRecordingFailure(error, StackTrace.current);
      throw error;
    }
    return kind;
  }

  String? _scopeIdIn(RequestOptions options) =>
      switch (options.uri.pathSegments) {
        ['v1', 'scopes', final scopeId, ...] => scopeId,
        _ => null,
      };

  void _record(
    MembershipOperationKind kind,
    RequestOptions options,
    _RequestState request,
    WholeAnswer answer, {
    required bool isReceived,
    required EventSpan span,
  }) {
    try {
      _book.recordOperation(
        _read(
          kind,
          options,
          request,
          answer,
          isReceived: isReceived,
          span: span,
        ),
      );
    } on Object catch (_, stackTrace) {
      // The original error may quote the body, which can carry a secret.
      _guard.keepRecordingFailure(
        StateError(
          '$_deviceName: the answer to ${kind.name} with status '
          '${answer.response.statusCode} cannot be read',
        ),
        stackTrace,
      );
    }
  }

  MembershipOperation _read(
    MembershipOperationKind kind,
    RequestOptions options,
    _RequestState request,
    WholeAnswer answer, {
    required bool isReceived,
    required EventSpan span,
  }) {
    final isApplied = answer.response.statusCode ~/ 100 == 2;
    final body = answer.bytes.isEmpty
        ? null
        : jsonDecode(utf8.decode(answer.bytes));
    final rejection = isApplied ? null : _rejectionIn(body);
    final path = options.uri.pathSegments;
    final data = options.data;
    var scopeId = _scopeIdIn(options);
    String? invitationId;
    int? expiresAt;
    String? memberId;
    String? displayName;
    switch (kind) {
      case MembershipOperationKind.changeDisplayName:
        displayName = (data as Map<String, Object?>)['displayName']! as String;
      case MembershipOperationKind.createInvitation:
        if (isApplied) {
          final created = body! as Map<String, Object?>;
          invitationId = created['invitationId']! as String;
          expiresAt = created['expiresAt']! as int;
          _invitationSecrets.keep(
            invitationId: invitationId,
            scopeId: scopeId!,
            secret: Uri.parse(created['link']! as String).fragment,
          );
        }
      case MembershipOperationKind.revokeInvitation:
        invitationId = path.last;
      case MembershipOperationKind.join:
        final invitation = _invitationSecrets.invitationWith(
          (data as Map<String, Object?>)['secret']! as String,
        );
        invitationId = invitation.invitationId;
        scopeId = isApplied
            ? (body! as Map<String, Object?>)['scopeId']! as String
            : invitation.scopeId;
      case MembershipOperationKind.removeMember:
        memberId = path.last;
      case MembershipOperationKind.offerOwnership:
        memberId = (data as Map<String, Object?>)['memberId']! as String;
      case MembershipOperationKind.leave:
      case MembershipOperationKind.endSharing:
      case MembershipOperationKind.withdrawOwnershipOffer:
      case MembershipOperationKind.acceptOwnershipOffer:
      case MembershipOperationKind.declineOwnershipOffer:
        break;
    }
    return MembershipOperation(
      deviceName: _deviceName,
      userName: _userName,
      kind: kind,
      scopeId: scopeId,
      invitationId: invitationId,
      expiresAt: expiresAt,
      memberId: memberId,
      displayName: displayName,
      operationId: options.headers[operationIdHeader] as String?,
      rejection: rejection,
      isReceived: isReceived,
      span: span,
      serverTime: request.serverTime,
      waitingCommandIds: request.waitingCommandIds,
    );
  }

  String _rejectionIn(Object? body) => switch (body) {
    {'type': final String type} when type.startsWith(apiProblemTypePrefix) =>
      type.substring(apiProblemTypePrefix.length),
    _ => throw const FormatException('The answer names no problem.'),
  };
}
