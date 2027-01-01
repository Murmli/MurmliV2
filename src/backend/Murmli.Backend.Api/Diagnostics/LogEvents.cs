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

    public const int LiveListenerStarted = 2007;

    public const int LiveListenerReconnected = 2008;

    public const int LiveListenerConnectionLost = 2009;

    public const int LiveListenerSelfCheckMissed = 2010;

    public const int ItemRefinementInterrupted = 2011;

    public const int RevenueCatRunInterrupted = 2012;

    public const int AccountStatusInterrupted = 2013;

    public const int SharedSubscriptionInvitationCreated = 2014;

    public const int SharedSubscriptionOperationCompleted = 2015;

    public const int SharedSubscriptionJoinExpired = 2016;

    public const int SharedSubscriptionDissolved = 2017;

    public const int MinimumAppVersionsUnreadable = 2018;

    public const int MinimumAppVersionChanged = 2019;
}
