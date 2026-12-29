import 'package:app/app/core/database/app_database.dart';
import 'package:app/app/core/sync/protocol/sync_response.dart';

/// Another member the device shows.
typedef LocalMember = ({String memberId, String name});

/// A list as the device shows it. Until its first round a new list has no
/// members and belongs to whoever created it.
typedef LocalList = ({
  String listId,
  bool isOwned,
  List<LocalMember> others,
  bool hasOpenOffer,
  bool isOfferedToOwnUser,
});

/// In the order of the [listIds], without those the device does not have.
Future<List<LocalList>> readLocalLists(
  AppDatabase database, {
  required Iterable<String> listIds,
}) async {
  final localIds = {
    for (final list in await database.select(database.shoppingLists).get())
      list.id,
  };
  return describeLocalLists(
    database,
    localListIds: listIds.where(localIds.contains),
  );
}

Future<List<LocalList>> describeLocalLists(
  AppDatabase database, {
  required Iterable<String> localListIds,
}) async {
  final members = await database.select(database.syncMembers).get();
  return [
    for (final listId in localListIds)
      _describe(listId, [
        for (final member in members)
          if (member.scopeId == listId &&
              member.state == SyncMemberState.active.name)
            member,
      ]),
  ];
}

LocalList _describe(String listId, List<SyncMember> members) {
  final own = members.where((member) => member.isOwn).firstOrNull;
  return (
    listId: listId,
    isOwned: own == null || own.role == 'owner',
    others: [
      for (final member in members)
        if (!member.isOwn) (memberId: member.memberId, name: member.name),
    ]..sort((first, second) => first.name.compareTo(second.name)),
    hasOpenOffer: members.any((member) => member.ownershipOffered),
    isOfferedToOwnUser: own?.ownershipOffered ?? false,
  );
}
