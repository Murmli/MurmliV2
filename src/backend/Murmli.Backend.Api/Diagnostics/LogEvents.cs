namespace Murmli.Backend.Api.Diagnostics;

internal static class LogEvents
{
    public const int UserCreated = 2000;

    public const int UserDeleted = 2001;

    public const int AuthUserDeletionFailed = 2002;

    public const int DatabaseUnavailable = 2003;

    public const int StaleAccountDeletionCompleted = 2004;

    public const int AccountResolutionFailed = 2005;

    public const int StaleAccountDeletionDeferred = 2006;
}
