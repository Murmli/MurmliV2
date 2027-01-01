import 'dart:math';

import '../../recording/account_access/account_access_history.dart';
import '../random_step.dart';

const _stepsPerHit = 10;

/// Of the hits on an account with all rights.
const _hitsPerLoss = 2;

/// Of [_hitsPerChange] hits on an account that lacks a right, the ones that
/// give everything back.
const _fullReturns = 2;
const _hitsPerChange = 3;

/// Every combination that lacks at least one right.
final List<AccountAccess> limitedAccountAccesses = [
  for (final mayWrite in [false, true])
    for (final mayShare in [false, true])
      for (final mayTakeOverOwnership in [false, true])
        if (!(mayWrite && mayShare && mayTakeOverOwnership))
          (
            mayWrite: mayWrite,
            mayShare: mayShare,
            mayTakeOverOwnership: mayTakeOverOwnership,
          ),
];

/// The raw values of a change of the rights of one account at one step.
typedef RandomAccountAccess = ({
  int occurrence,
  int user,
  int outcome,
  int combination,
});

/// Draws every value for every step, used or not, from a sequence of its own,
/// which leaves everything else the seed draws as it is.
class RandomAccountAccessGenerator {
  RandomAccountAccessGenerator(int seed)
    : _random = Random(seed + 3 * rawValues);

  final Random _random;

  RandomAccountAccess next() => (
    occurrence: _random.nextInt(rawValues),
    user: _random.nextInt(rawValues),
    outcome: _random.nextInt(rawValues),
    combination: _random.nextInt(rawValues),
  );
}

/// Null hits no account.
RandomAccountAccess? pickAccountAccessHit(RandomAccountAccess drawn) =>
    drawn.occurrence % _stepsPerHit == 0 ? drawn : null;

/// The next rights of an account that has the [current] ones, or null if it
/// keeps them.
AccountAccess? pickAccountAccess(
  RandomAccountAccess drawn, {
  required AccountAccess current,
}) {
  if (current == fullAccountAccess) {
    return drawn.outcome % _hitsPerLoss == 0
        ? pickTarget(drawn.combination, limitedAccountAccesses)
        : null;
  }
  if (drawn.outcome % _hitsPerChange < _fullReturns) {
    return fullAccountAccess;
  }
  return pickTarget(drawn.combination, [
    for (final access in limitedAccountAccesses)
      if (access != current) access,
  ]);
}
