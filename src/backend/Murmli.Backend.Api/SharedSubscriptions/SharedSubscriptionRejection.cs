namespace Murmli.Backend.Api.SharedSubscriptions;

// The outcomes shared with the sharing of scopes are those of SyncMembershipRejection
internal static class SharedSubscriptionRejection
{
    public const string NotPayer = "notSharedSubscriptionPayer";

    public const string PayerCannotJoin = "payerCannotJoin";

    public const string RefundLocked = "accountRefundLocked";

    public const string AlreadyShared = "alreadyInSharedSubscription";

    public const string NotShared = "notInSharedSubscription";

    public const string Full = "sharedSubscriptionFull";

    public const string JoinNotOpen = "sharedSubscriptionJoinNotOpen";

    public const string OfferNotOpen = "sharedSubscriptionOfferNotOpen";
}
