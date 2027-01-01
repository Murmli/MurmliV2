import 'package:flutter_test/flutter_test.dart';

import '../order/event_span.dart';
import 'account_access_history.dart';

const _withoutWriting = (
  mayWrite: false,
  mayShare: true,
  mayTakeOverOwnership: true,
);
const _withoutSharing = (
  mayWrite: true,
  mayShare: false,
  mayTakeOverOwnership: true,
);

void main() {
  late AccountAccessHistory history;

  setUp(() => history = AccountAccessHistory());

  void change(AccountAccess access, EventSpan span) =>
      history.noteChange('user 1', access, span: span);

  Set<AccountAccess> possibleDuring(EventSpan span) =>
      history.possibleDuring('user 1', span);

  for (final (description, request, possible) in [
    ('EndedBefore', const EventSpan(5, 6), {_withoutWriting}),
    (
      'Overlapping',
      const EventSpan(4, 6),
      {fullAccountAccess, _withoutWriting},
    ),
    ('BegunAfter', const EventSpan(1, 2), {fullAccountAccess}),
  ]) {
    test('possibleDuring_Change${description}_LeavesItsRights', () {
      change(_withoutWriting, const EventSpan(3, 4));

      expect(possibleDuring(request), possible);
    });
  }

  test('possibleDuring_TwoOverlappingChanges_AddsBothToTheEarlierRights', () {
    change(_withoutWriting, const EventSpan(3, 4));
    change(_withoutSharing, const EventSpan(5, 6));

    expect(possibleDuring(const EventSpan(2, 7)), {
      fullAccountAccess,
      _withoutWriting,
      _withoutSharing,
    });
  });

  test('possibleDuring_SeveralEndedChanges_LeavesOnlyTheLast', () {
    change(_withoutWriting, const EventSpan(1, 2));
    change(_withoutSharing, const EventSpan(3, 4));

    expect(possibleDuring(const EventSpan(5, 6)), {_withoutSharing});
  });

  test('possibleDuring_ChangeOfAnotherUser_DoesNotCount', () {
    history.noteChange('user 2', _withoutWriting, span: const EventSpan(1, 2));

    expect(possibleDuring(const EventSpan(3, 4)), {fullAccountAccess});
  });

  test('endAccount_NextAccount_MayDoEverything', () {
    change(_withoutWriting, const EventSpan(1, 2));
    history.endAccount('user 1');

    expect(possibleDuring(const EventSpan(3, 4)), {fullAccountAccess});
    expect(history.latestOf('user 1'), fullAccountAccess);
  });
}
