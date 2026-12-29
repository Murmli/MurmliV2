/// Rare sequences of operations on shared lists.
enum SharingEffect {
  rejoinAfterLeaving,

  /// Also after the owner ended the sharing.
  rejoinAfterRemoval,

  /// The owner deleted a list that somebody had left.
  deletionAfterLeaving,
  formerOwnerDeletionRejected,
  acceptedOffer,
  repetitionAfterLostAnswer,

  /// The user lost the list again.
  joinUndoneByRestore,

  /// The user got the list back. The owner may also have ended the sharing.
  removalUndoneByRestore,
  transferUndoneByRestore,
  memberAccountDeleted,

  /// Other members lost the list.
  ownerAccountDeleted,
  ownerAccountDeletedWithOpenOffer,

  /// The list stayed, because another member had accepted it before.
  formerOwnerAccountDeleted,
}
