import 'package:app/app/core/sync/sync_core.dart';
import 'package:app/app/features/shopping_list/providers/lists/opened_shopping_list_provider.dart';
import 'package:app/app/features/shopping_list/views/sharing/members/shopping_list_member_circles.dart';
import 'package:app/app/features/shopping_list/widgets/sharing/members/members_sheet.dart';
import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:hooks_riverpod/misc.dart' show Override;

import 'invitations.dart';
import 'shopping_list_tab.dart';

Future<ProviderContainer> openSharedListTab(
  WidgetTester tester,
  FakeInvitationServer server, {
  required List<Map<String, Object?>> scopes,
  required String listId,
  List<Override> overrides = const [],
}) async {
  tester.view
    ..physicalSize = const Size(400, 1000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final clock = Clock(tester.binding.clock.now);
  server
    ..clock = clock
    ..scopes = scopes;
  final container = await openShoppingListTab(
    tester,
    clock: clock,
    overrides: [inBackground, ...overrides],
  );
  server.connect(container);
  await tester.runAsync(container.read(syncCoreProvider).runRound);
  await settleJoining(tester);
  container.read(openedShoppingListProvider.notifier).open(listId);
  await settleJoining(tester);
  return container;
}

Future<void> tapMemberCircles(WidgetTester tester) async {
  await tester.tap(find.byType(ShoppingListMemberCircles));
  await settleJoining(tester);
  expect(find.byType(MembersSheet), findsOneWidget);
}
