namespace Murmli.Backend.Api.Accounts;

internal sealed class AccountStatusOptions
{
    public const string SectionName = "AccountStatus";

    public bool BackgroundEnabled { get; init; } = true;
}
