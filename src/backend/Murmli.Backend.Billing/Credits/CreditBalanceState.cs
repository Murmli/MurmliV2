namespace Murmli.Backend.Billing.Credits;

// The own balance of the account, also while the payer of a shared subscription pays for it
public sealed record CreditBalanceState(Guid AccountId, long Balance, bool IsPaidByOther, bool IsRefundLocked);
