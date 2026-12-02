namespace Murmli.Backend.Api.Diagnostics;

internal static class LiveConnectionRejection
{
    public const string AccountGone = "account_gone";

    public const string InvalidRequest = "invalid_request";

    public const string RateLimited = "rate_limited";

    public const string ConnectionLimit = "connection_limit";
}
