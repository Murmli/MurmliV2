import 'package:hooks_riverpod/hooks_riverpod.dart'
    show ProviderListenableSelect;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../../core/account_status/synced_account_status_provider.dart';
import '../../../../core/lifecycle/app_foreground_provider.dart';
import '../../../../core/router/overlay_open_provider.dart';
import '../../../../core/sync/protocol/sync_response.dart';
import '../../../../core/sync/sync_core.dart';
import '../../../../core/sync/sync_notice.dart';
import '../../models/notices/pending_sync_notices.dart';
import '../lists/opened_shopping_list_provider.dart';

part 'shopping_sync_notices_provider.g.dart';

@Riverpod(keepAlive: true)
class ShoppingSyncNotices extends _$ShoppingSyncNotices {
  final _takenIds = <int>{};

  @override
  PendingSyncNotices build() {
    final notices = ref.watch(syncNoticesProvider).value ?? const [];
    // The notices and the lists arrive in no fixed order, so the notice of the
    // opened list is left to the list switcher before and after it vanished.
    final (openedListId, vanishedListId) = ref.watch(
      openedShoppingListProvider.select(
        (state) => (state.listId, state.notice?.listId),
      ),
    );
    final isOverlayOpen = ref.watch(overlayOpenProvider);
    if (!ref.watch(appForegroundProvider) || isOverlayOpen) {
      return const PendingSyncNotices();
    }
    final pendingNotices = notices.where(
      (notice) => !_takenIds.contains(notice.id),
    );
    final removedLists = [
      for (final notice in pendingNotices)
        if (notice.kind == SyncNoticeKind.removedScope &&
            notice.scopeId != openedListId &&
            notice.scopeId != vanishedListId)
          notice,
    ];
    final unappliedChanges = [
      for (final notice in pendingNotices)
        if (notice.kind != SyncNoticeKind.removedScope) notice,
    ];
    return PendingSyncNotices(
      removedListNoticeIds: [for (final notice in removedLists) notice.id],
      removedListNames: [for (final notice in removedLists) notice.label ?? ''],
      unappliedChangeNoticeIds: [
        for (final notice in unappliedChanges) notice.id,
      ],
      isClockAhead: unappliedChanges.any(
        (notice) => notice.reason == SyncRejectionReason.clockAhead.name,
      ),
      isRejectedForAccount: unappliedChanges.any(
        (notice) =>
            notice.reason == SyncRejectionReason.accountMayNotWrite.name,
      ),
    );
  }

  /// Whether the account is known to have the right to write by now, so a
  /// rejection because of it no longer needs an explanation.
  Future<bool> accountMayWriteAgain() async =>
      (await readStoredAccountStatus(ref.container))?.mayWrite ?? false;

  /// Hands the pending notices over for showing, so they are not pending
  /// again while they wait for their turn.
  PendingSyncNotices take() {
    final taken = state;
    _takenIds
      ..addAll(taken.removedListNoticeIds)
      ..addAll(taken.unappliedChangeNoticeIds);
    state = const PendingSyncNotices();
    return taken;
  }

  /// Makes taken notices pending again that nobody could see.
  void giveBack(List<int> noticeIds) {
    _takenIds.removeAll(noticeIds);
    ref.invalidateSelf();
  }

  Future<void> dismiss(List<int> noticeIds) async {
    final core = ref.read(syncCoreProvider);
    for (final noticeId in noticeIds) {
      await core.dismissNotice(noticeId);
    }
  }
}
