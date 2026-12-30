import 'package:flutter_test/flutter_test.dart';

import '../recorded_exchanges.dart';
import 'former_account_rule.dart';

const _scopeId = '00000000-0000-0000-0000-000000000001';

void main() {
  late ExchangeRecorder recorder;
  late FormerAccountRule rule;

  setUp(() {
    recorder = ExchangeRecorder()
      ..record(
        scopes: [
          listBlock(_scopeId, records: [listRecord('old record')]),
        ],
      );
    rule = FormerAccountRule()
      ..noteAccountEnd(recorder.book.exchanges.toList());
  });

  List<String> check() => rule.check(recorder.book.exchanges.last);

  Matcher names(String id) => contains(
    allOf(contains('former account: device a'), contains('names $id of')),
  );

  test('check_IdsOfTheNewAccount_AreFine', () {
    recorder.record(
      commands: [listCommand('rename', kind: 'setFields', listId: 'new')],
      scopes: [
        listBlock('new', records: [listRecord('new record')]),
      ],
    );

    expect(check(), isEmpty);
  });

  test('check_IdOfTheFirstOfTwoEndedAccounts_IsReportedForEveryUser', () {
    rule.noteAccountEnd(const []);
    recorder.record(
      deviceName: 'device c',
      userName: 'user 2',
      scopes: [listBlock(_scopeId)],
    );

    expect(check(), [contains('device c'), contains('device c')]);
  });

  test('check_AnswerNamesSomethingOld_IsReported', () {
    recorder.record(scopes: [listBlock(_scopeId)]);
    expect(check(), names(_scopeId));

    recorder.record(
      scopes: [
        listBlock('new', records: [listRecord('old record')]),
      ],
    );
    expect(check(), names('old record'));

    recorder.record(
      scopes: [
        listBlock(
          'new',
          deletedRecords: [
            {'dataType': 'shoppingListItem', 'id': 'old record'},
          ],
        ),
      ],
    );
    expect(check(), names('old record'));

    recorder.record(
      scopes: [
        {...listBlock('new'), 'members': listBlock(_scopeId)['members']},
      ],
    );
    expect(check(), names('member of $_scopeId'));

    recorder.record(
      removedScopes: [
        {'scopeId': _scopeId, 'removedByOwnAccount': true},
      ],
    );
    expect(check(), names(_scopeId));

    recorder.record(token: tokenOf({_scopeId: (epoch: 1, version: 1)}));
    expect(check(), names(_scopeId));
  });

  test('check_CommandForSomethingOldWithoutAnAnswer_IsReported', () {
    final command = listCommand('rename', kind: 'setFields', listId: 'new');

    recorder.record(
      commands: [
        {...command, 'scopeId': _scopeId},
      ],
      statusCode: 410,
    );
    expect(check(), names(_scopeId));

    recorder.record(
      commands: [
        {...command, 'recordId': 'old record'},
      ],
      statusCode: 410,
    );
    expect(check(), names('old record'));
  });
}
