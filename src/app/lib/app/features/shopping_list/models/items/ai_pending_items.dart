/// The items of all lists of an account by whether they still wait for the AI.
typedef AiPendingItems = ({
  String? accountId,
  Set<String> pendingIds,
  Set<String> settledIds,
});
