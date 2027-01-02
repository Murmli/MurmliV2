import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/account_statuses.dart';

void main() {
  for (final (reason, expected) in [
    ('subscription', true),
    ('credits', false),
    ('somethingNew', false),
  ]) {
    test('isBasedOnSubscription for the reason $reason is $expected', () {
      final status = subscriptionStatus.copyWith(reason: reason);

      expect(status.isBasedOnSubscription, expected);
    });
  }
}
