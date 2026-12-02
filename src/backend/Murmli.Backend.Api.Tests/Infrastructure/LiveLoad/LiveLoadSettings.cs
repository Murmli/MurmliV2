using Murmli.Backend.Api.Tests.Infrastructure.SyncLoad;

namespace Murmli.Backend.Api.Tests.Infrastructure.LiveLoad;

internal sealed record LiveLoadSettings(int Connections, int Writers, int MembersPerScope, int ShutdownWindowSeconds)
{
    public static LiveLoadSettings FromEnvironment() =>
        new(
            SyncLoadSettings.Read("LIVE_LOAD_CONNECTIONS", 1_000, 1, 20_000),
            SyncLoadSettings.Read("LIVE_LOAD_WRITERS", 10, 1, 1_000),
            SyncLoadSettings.Read("LIVE_LOAD_MEMBERS_PER_SCOPE", 10, 2, 42),
            SyncLoadSettings.Read("LIVE_LOAD_SHUTDOWN_WINDOW_SECONDS", 60, 0, 3_600)
        );
}
