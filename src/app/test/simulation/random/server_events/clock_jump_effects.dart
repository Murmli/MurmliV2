import '../../recording/sync_book.dart';

enum ClockJumpEffect {
  clockJump,

  /// The full state of a scope the device did not have yet, which needs no
  /// jump.
  fullStateOfNewScope,
  fullStateOfKnownScope,
  commandDecidedAnew,
}

/// The effects that show in the answers. A full state only counts if the answer
/// did not cover all scopes. A command counts once when the server decided about
/// it before and after the jump.
Iterable<ClockJumpEffect> effectsIn(
  List<SyncExchange> exchanges, {
  required int? exchangeCountAtJump,
}) sync* {
  final knownScopeIds = <String, Set<String>>{};
  final forgottenIds = <String>{};
  for (final (index, exchange) in exchanges.indexed) {
    final SyncExchange(:deviceName, :response) = exchange;
    if (response == null) {
      continue;
    }
    if (!response.coversAllScopes) {
      for (final block in response.scopes) {
        if (block.fullState) {
          yield (knownScopeIds[deviceName] ?? const {}).contains(block.scopeId)
              ? ClockJumpEffect.fullStateOfKnownScope
              : ClockJumpEffect.fullStateOfNewScope;
        }
      }
    }
    if (exchange.isReceived) {
      knownScopeIds[deviceName] = {...response.tokenState.scopeVersions.keys};
    }
    for (final result in response.results) {
      if (exchangeCountAtJump == null ||
          !result.isFinal ||
          result.isAppliedListDeletion) {
        continue;
      }
      if (index < exchangeCountAtJump) {
        forgottenIds.add(result.command.id);
      } else if (forgottenIds.remove(result.command.id)) {
        yield ClockJumpEffect.commandDecidedAnew;
      }
    }
  }
}
