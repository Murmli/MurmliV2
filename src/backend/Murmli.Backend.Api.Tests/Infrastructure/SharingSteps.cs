namespace Murmli.Backend.Api.Tests.Infrastructure;

internal static class SharingSteps
{
    public static async Task<(SyncTestDevice Owner, Guid BoardId)> CreateBoardAsync(ApiHost api)
    {
        var owner = await SyncTestDevice.SignInAsync(api);
        var boardId = Guid.NewGuid();
        await owner.ApplyAllAsync(owner.CreateBoard(boardId, api.TimeProvider.GetUtcNow(), "board"));
        return (owner, boardId);
    }

    public static async Task<Guid> AddMemberAsync(ApiHost api, SyncTestDevice owner, SyncTestDevice member, Guid scopeId)
    {
        // Member entries are read in the order of their creation time, so each join gets its own instant
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        var invitation = await owner.CreateValidInvitationAsync(scopeId);
        Assert.Equal(scopeId, await member.JoinValidAsync(invitation.GetSecret()));
        return Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, scopeId), entry => entry.AccountId == member.AccountId).Id;
    }

    public static async Task<(Guid MemberId, Guid CardId)> AddFormerMemberAsync(ApiHost api, SyncTestDevice owner, SyncTestDevice member, Guid boardId)
    {
        var memberId = await AddMemberAsync(api, owner, member, boardId);
        var cardId = Guid.NewGuid();
        // Leaving removes an entry that no record references, so the card keeps it as a former entry
        await member.ApplyAllAsync(member.CreateCard(boardId, cardId, api.TimeProvider.GetUtcNow(), "card"));
        await member.LeaveValidAsync(boardId);
        return (memberId, cardId);
    }
}
