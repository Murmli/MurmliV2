import 'package:app/app/features/credits/views/credit_balance_button.dart';
import 'package:app/app/features/shopping_list/models/sync_status/sync_status.dart';
import 'package:app/app/features/shopping_list/views/sync_status/sync_status_line.dart';
import 'package:material_ui/material_ui.dart';
import 'package:widgetbook/widgetbook.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

import '../../../../support/credits/sample_credits.dart';

Widget _lines({
  required int checkedCount,
  required int totalCount,
  Widget? trailing,
}) => Column(
  mainAxisAlignment: MainAxisAlignment.center,
  children: [
    for (final status in SyncStatus.values)
      SyncStatusLine(
        status: status,
        waitingChangeCount: 2,
        checkedCount: checkedCount,
        totalCount: totalCount,
        onTap: () {},
        trailing: trailing,
      ),
  ],
);

@widgetbook.UseCase(
  name: 'Default',
  type: SyncStatusLine,
  path: '[Features]/Shopping list/Sync status',
)
Widget defaultSyncStatusLine(BuildContext context) => Center(
  child: SyncStatusLine(
    status: context.knobs.object.dropdown(
      label: 'Status',
      options: SyncStatus.values,
      labelBuilder: (status) => status.name,
    ),
    waitingChangeCount: context.knobs.int.input(
      label: 'Waiting changes',
      initialValue: 2,
    ),
    checkedCount: context.knobs.int.input(label: 'Checked', initialValue: 3),
    totalCount: context.knobs.int.input(label: 'Total', initialValue: 20),
    onTap: () {},
  ),
);

@widgetbook.UseCase(
  name: 'All states',
  type: SyncStatusLine,
  path: '[Features]/Shopping list/Sync status',
)
Widget allStatesSyncStatusLine(BuildContext context) =>
    _lines(checkedCount: 3, totalCount: 20);

@widgetbook.UseCase(
  name: 'With credits',
  type: SyncStatusLine,
  path: '[Features]/Shopping list/Sync status',
)
Widget withCreditsSyncStatusLine(BuildContext context) => _lines(
  checkedCount: 3,
  totalCount: 20,
  trailing: CreditBalanceButton(
    state: sampleCredits(balance: 1234),
    onTap: () {},
  ),
);

@widgetbook.UseCase(
  name: 'All checked',
  type: SyncStatusLine,
  path: '[Features]/Shopping list/Sync status',
)
Widget allCheckedSyncStatusLine(BuildContext context) =>
    _lines(checkedCount: 20, totalCount: 20);

@widgetbook.UseCase(
  name: 'Empty list',
  type: SyncStatusLine,
  path: '[Features]/Shopping list/Sync status',
)
Widget emptyListSyncStatusLine(BuildContext context) =>
    _lines(checkedCount: 0, totalCount: 0);
