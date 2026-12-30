/// What only happens where the operations on shared lists overlap requests of
/// other devices.
enum SharingOverlap {
  operationBesideExchange,

  /// Another order of the server would not have allowed the result of the
  /// command.
  resultByOpenOrder,

  /// The operation concerned the same list.
  listDeletionBesideOperation,
}
