namespace Murmli.Backend.Billing.Access;

public sealed record AccountAccess(string Reason, bool IsRefundLocked, bool IsAiLocked, bool IsLocked)
{
    public bool MayWrite => !IsLocked && Reason != AccountAccessReason.None;

    public bool MayShare => !IsLocked && Reason == AccountAccessReason.Subscription;

    public bool MayTakeOverOwnership => !IsLocked && Reason == AccountAccessReason.Subscription;
}
