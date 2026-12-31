namespace Murmli.Backend.Billing.Access;

public sealed record AccountAccess(string Reason, bool IsRefundLocked, bool IsAiLocked)
{
    public bool MayWrite => Reason != AccountAccessReason.None;

    public bool MayShare => Reason == AccountAccessReason.Subscription;

    public bool MayTakeOverOwnership => Reason == AccountAccessReason.Subscription;
}
