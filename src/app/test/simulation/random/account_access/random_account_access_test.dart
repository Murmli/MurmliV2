import 'package:flutter_test/flutter_test.dart';

import '../../recording/account_access/account_access_history.dart';
import '../../recording/order/event_span.dart';
import '../random_step.dart';
import 'account_access.dart';
import 'account_access_effects.dart';
import 'random_account_access.dart';

const _userNames = ['user 1', 'user 2', 'user 3'];

void main() {
  List<RandomAccountAccess> draw(int seed, int count) {
    final generator = RandomAccountAccessGenerator(seed);
    return [for (var index = 0; index < count; index++) generator.next()];
  }

  test('a seed keeps the changes it had in earlier versions', () {
    expect(draw(17, 2), [
      (
        occurrence: 415446081,
        user: 4171190416,
        outcome: 2804635437,
        combination: 3776611859,
      ),
      (
        occurrence: 38877647,
        user: 3008139886,
        outcome: 2493014310,
        combination: 1654498170,
      ),
    ]);
  });

  test('a step hits an account at one step in ten', () {
    const count = 60000;

    expect(
      draw(17, count).map(pickAccountAccessHit).nonNulls.length,
      closeTo(count / 10, count * 0.005),
    );
  });

  group('pickAccountAccess', () {
    const count = 10000;

    List<AccountAccess?> pickAll(AccountAccess current) => [
      for (final drawn in draw(17, count))
        pickAccountAccess(drawn, current: current),
    ];

    test('an account with all rights loses each combination, in half of the '
        'cases', () {
      final picked = pickAll(fullAccountAccess);

      expect(limitedAccountAccesses, hasLength(7));
      expect(picked.nonNulls.toSet(), limitedAccountAccesses.toSet());
      expect(picked.nonNulls.length, closeTo(count / 2, count * 0.02));
    });

    test('an account that lacks a right gets all of them back in two thirds of '
        'the cases and otherwise another combination', () {
      for (final current in limitedAccountAccesses) {
        final picked = pickAll(current);

        expect(picked.toSet(), {
          fullAccountAccess,
          ...limitedAccountAccesses.where((access) => access != current),
        });
        expect(
          picked.where((access) => access == fullAccountAccess).length,
          closeTo(count * 2 / 3, count * 0.02),
        );
      }
    });
  });

  test('the seeds 1 to 5 with 100 steps take and return every right', () {
    final kinds = <AccountAccessChangeKind>{};
    for (var seed = 1; seed <= 5; seed++) {
      final latest = <String, AccountAccess>{};
      final recorded = <RecordedAccountAccess>[];
      for (final drawn in draw(seed, 100).map(pickAccountAccessHit).nonNulls) {
        final userName = pickTarget(drawn.user, _userNames);
        final access = pickAccountAccess(
          drawn,
          current: latest[userName] ?? fullAccountAccess,
        );
        if (access != null) {
          latest[userName] = access;
          recorded.add((
            userName: userName,
            access: access,
            span: const EventSpan(1, 2),
            isNewAccount: false,
          ));
        }
      }
      kinds.addAll(accountAccessChangesIn(recorded));
    }

    expect(kinds, AccountAccessChangeKind.values.toSet());
  });
}
