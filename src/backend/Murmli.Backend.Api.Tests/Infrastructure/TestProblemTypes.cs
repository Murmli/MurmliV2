namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class TestProblemTypes
{
    public const string AccountGone = "tag:murmli.de,2026:account-gone";

    public const string DisplayNameChangeLimitReached = "tag:murmli.de,2026:display-name-change-limit-reached";

    public const string DisplayNameInvalid = "tag:murmli.de,2026:display-name-invalid";

    public const string InvalidRequest = "tag:murmli.de,2026:invalid-request";

    public const string InvitationLimitReached = "tag:murmli.de,2026:invitation-limit-reached";

    public const string NotScopeOwner = "tag:murmli.de,2026:not-scope-owner";

    public const string RateLimited = "tag:murmli.de,2026:rate-limited";

    public const string RequestTooLarge = "tag:murmli.de,2026:request-too-large";

    public const string ScopeNotFound = "tag:murmli.de,2026:scope-not-found";

    public const string ServiceUnavailable = "tag:murmli.de,2026:service-unavailable";
}
