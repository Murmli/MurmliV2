import 'package:app/app/features/shopping_list/models/sharing/join_list_state.dart';
import 'package:app/app/features/shopping_list/views/sharing/join_list_view.dart';
import 'package:material_ui/material_ui.dart';
import 'package:murmli_widgetbook/support/account/sample_display_name.dart';
import 'package:murmli_widgetbook/support/shopping_list/sample_list_names.dart';
import 'package:widgetbook_annotation/widgetbook_annotation.dart' as widgetbook;

class _JoinDemo extends StatelessWidget {
  const _JoinDemo(this.state);

  final JoinListState state;

  @override
  Widget build(BuildContext context) =>
      JoinListView(state: state, onJoin: () {}, onRetry: () {}, onClose: () {});
}

@widgetbook.UseCase(
  name: 'Loading',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget loadingJoinListView(BuildContext context) =>
    const _JoinDemo(JoinListLoading());

@widgetbook.UseCase(
  name: 'Preview',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget previewJoinListView(BuildContext context) => const _JoinDemo(
  JoinListPreview(listName: sampleListName, ownerName: sampleDisplayName),
);

@widgetbook.UseCase(
  name: 'Preview without a list name',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget unnamedJoinListView(BuildContext context) => const _JoinDemo(
  JoinListPreview(listName: '', ownerName: sampleDisplayName),
);

@widgetbook.UseCase(
  name: 'Joining',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget joiningJoinListView(BuildContext context) => const _JoinDemo(
  JoinListPreview(
    listName: sampleListName,
    ownerName: sampleDisplayName,
    isJoining: true,
  ),
);

@widgetbook.UseCase(
  name: 'Joined, list is loading',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget joinedJoinListView(BuildContext context) =>
    const _JoinDemo(JoinListJoined(listId: 'list'));

@widgetbook.UseCase(
  name: 'Joined, list is delayed',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget delayedJoinListView(BuildContext context) =>
    const _JoinDemo(JoinListJoined(listId: 'list', isListDelayed: true));

@widgetbook.UseCase(
  name: 'Expired',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget expiredJoinListView(BuildContext context) =>
    const _JoinDemo(JoinListFailed(JoinListFailureReason.expired));

@widgetbook.UseCase(
  name: 'Invalid',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget invalidJoinListView(BuildContext context) =>
    const _JoinDemo(JoinListFailed(JoinListFailureReason.invalid));

@widgetbook.UseCase(
  name: 'Unknown kind',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget unsupportedJoinListView(BuildContext context) =>
    const _JoinDemo(JoinListFailed(JoinListFailureReason.unsupported));

@widgetbook.UseCase(
  name: 'List full',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget listFullJoinListView(BuildContext context) =>
    const _JoinDemo(JoinListFailed(JoinListFailureReason.listFull));

@widgetbook.UseCase(
  name: 'Too many shared lists',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget tooManySharedListsJoinListView(BuildContext context) =>
    const _JoinDemo(JoinListFailed(JoinListFailureReason.tooManySharedLists));

@widgetbook.UseCase(
  name: 'Rate limited',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget rateLimitedJoinListView(BuildContext context) => const _JoinDemo(
  JoinListFailed(
    JoinListFailureReason.rateLimited,
    retryAfter: Duration(seconds: 42),
  ),
);

@widgetbook.UseCase(
  name: 'No answer',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget unansweredJoinListView(BuildContext context) =>
    const _JoinDemo(JoinListFailed(JoinListFailureReason.unanswered));

@widgetbook.UseCase(
  name: 'Failed',
  type: JoinListView,
  path: '[Features]/Shopping list/Sharing',
)
Widget failedJoinListView(BuildContext context) =>
    const _JoinDemo(JoinListFailed(JoinListFailureReason.failed));
