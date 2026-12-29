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
}
