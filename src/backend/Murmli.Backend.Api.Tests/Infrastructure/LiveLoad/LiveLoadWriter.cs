using System.Diagnostics;
using Murmli.Backend.Api.Tests.Infrastructure.SyncLoad;

namespace Murmli.Backend.Api.Tests.Infrastructure.LiveLoad;

internal sealed class LiveLoadWriter
{
    private readonly SyncLoadAccount account;

    private readonly Guid itemId;

    private LiveLoadWriter(SyncLoadAccount account, Guid itemId, IReadOnlyList<LiveLoadClient> memberConnections, long lastJoinStarted)
    {
        this.account = account;
        this.itemId = itemId;
        MemberConnections = memberConnections;
        LastJoinStarted = lastJoinStarted;
    }

    public IReadOnlyList<LiveLoadClient> MemberConnections { get; }

    public long LastJoinStarted { get; }

    public long Started { get; private set; }

    public static async Task<LiveLoadWriter> CreateAsync(HttpClient httpClient, IReadOnlyList<IReadOnlyList<LiveLoadClient>> memberAccounts)
    {
        var account = await SyncLoadAccount.CreateAsync(httpClient, listCount: 1);
        var listId = account.ListIds[0];
        var itemId = Guid.NewGuid();
        await account.ApplyAsync([SyncLoadCommands.CreateItem(listId, itemId, TimeProvider.System.GetUtcNow(), SyncTestDevice.ItemFields("Milch"))]);
        var secret = await account.Writer.CreateInvitationSecretAsync(listId);
        var lastJoinStarted = 0L;
        foreach (var memberAccount in memberAccounts)
        {
            lastJoinStarted = Stopwatch.GetTimestamp();
            await memberAccount[0].Device.JoinAsync(secret);
        }

        return new LiveLoadWriter(account, itemId, [.. memberAccounts.SelectMany(memberAccount => memberAccount)], lastJoinStarted);
    }

    public async Task ChangeAsync()
    {
        Started = Stopwatch.GetTimestamp();
        await account.ApplyAsync([SyncLoadCommands.SetItemName(account.ListIds[0], itemId, TimeProvider.System.GetUtcNow(), "Milch 2")]);
    }
}
