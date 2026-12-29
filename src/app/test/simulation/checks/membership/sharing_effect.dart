/// Rare sequences of operations on shared lists.
enum SharingEffect {
  rejoinAfterLeaving,

  /// Also after the owner ended the sharing.
  rejoinAfterRemoval,
  joinWithEndedInvitation,
  joinWithExpiredInvitation,

  /// The owner deleted a list that somebody had left.
  deletionAfterLeaving,
  formerOwnerDeletionRejected,
  acceptedOffer,
  repetitionAfterLostAnswer,
}
