namespace Murmli.Backend.Data.Billing;

public class BillingSettingChange
{
    public required Guid Id { get; init; }

    public required string SettingName { get; init; }

    // Null once the account is deleted
    public Guid? AccountId { get; init; }

    public required DateTimeOffset ChangedAt { get; init; }

    // Null if the setting had no row
    public string? OldValue { get; init; }

    public required string NewValue { get; init; }
}
