namespace Murmli.Backend.Sync.Membership;

public static class SyncMembershipRejection
{
    public const string ScopeNotFound = "scopeNotFound";

    public const string NotScopeOwner = "notScopeOwner";

    public const string OwnerCannotLeave = "ownerCannotLeave";

    public const string MemberNotFound = "memberNotFound";

    public const string ScopeFull = "scopeFull";

    public const string MembershipLimitReached = "membershipLimitReached";

    public const string OwnedScopeLimitReached = "ownedScopeLimitReached";

    public const string OwnershipOfferNotFound = "ownershipOfferNotFound";

    public const string InvitationNotFound = "invitationNotFound";

    public const string InvitationExpired = "invitationExpired";

    public const string InvitationLimitReached = "invitationLimitReached";

    public const string AccountLocked = "accountLocked";

    public const string AccountMayNotShare = "accountMayNotShare";

    public const string AccountMayNotTakeOverOwnership = "accountMayNotTakeOverOwnership";

    public const string AccountGone = "accountGone";

    public const string OperationConflict = "operationConflict";
}
