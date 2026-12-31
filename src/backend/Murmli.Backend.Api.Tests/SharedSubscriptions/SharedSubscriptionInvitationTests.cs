using System.Buffers.Text;
using System.Net;
using System.Security.Cryptography;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.SharedSubscriptions;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Billing;
using static Murmli.Backend.Api.Tests.Infrastructure.SharedSubscriptionSteps;

namespace Murmli.Backend.Api.Tests.SharedSubscriptions;

public class SharedSubscriptionInvitationTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private static readonly TimeSpan InvitationLifetime = TimeSpan.FromDays(5);

    private static readonly TimeSpan EndedInvitationRetention = TimeSpan.FromDays(1);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private static CancellationToken CancellationToken => TestContext.Current.CancellationToken;

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task Invite_FirstInvitation_OpensTheSharedSubscription()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var before = await payer.ReadSharedSubscriptionAsync();
        Assert.Equal(("none", null, true), (before.Role, before.PayerName, before.MayInvite));
        Assert.Empty((await payer.ReadSharedSubscriptionOverviewAsync()).Invitations);

        var invitation = await payer.InviteToSubscriptionValidAsync();

        var now = api.TimeProvider.GetUtcNow();
        Assert.StartsWith("https://invite.test/family#", invitation.Link, StringComparison.Ordinal);
        Assert.Equal((now + InvitationLifetime).ToUnixTimeMilliseconds(), invitation.ExpiresAt);
        var state = await payer.ReadSharedSubscriptionAsync();
        Assert.Equal(
            ("payer", payer.DisplayName, true, now.ToUnixTimeMilliseconds()),
            (state.Role, state.PayerName, state.MayInvite, state.ServerTime)
        );
        var overview = await payer.ReadSharedSubscriptionOverviewAsync();
        var listed = Assert.Single(overview.Invitations);
        Assert.Equal((invitation.InvitationId, invitation.ExpiresAt), (listed.InvitationId, listed.ExpiresAt));
        Assert.Equal(now.ToUnixTimeMilliseconds(), overview.ServerTime);
    }

    [Fact]
    public async Task Invite_SecondInvitation_KeepsTheFirstValid()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        var first = await payer.InviteToSubscriptionValidAsync();
        api.TimeProvider.Advance(TimeSpan.FromHours(1));

        var second = await payer.InviteToSubscriptionValidAsync();

        Assert.Equal(
            [first.InvitationId, second.InvitationId],
            (await payer.ReadSharedSubscriptionOverviewAsync()).Invitations.Select(invitation => invitation.InvitationId)
        );
        await person.PreviewSubscriptionAsync(first.GetSecret()).SucceedAsync();
        await person.PreviewSubscriptionAsync(second.GetSecret()).SucceedAsync();
        Assert.Equal(1, await CountAsync<SharedSubscription>(api));
    }

    [Fact]
    public async Task Invite_StoresOnlyTheHashOfTheSecret()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);

        var secret = Base64Url.DecodeFromChars((await payer.InviteToSubscriptionValidAsync()).GetSecret());

        Assert.Equal(
            SHA256.HashData(secret),
            await api.QueryDatabaseAsync(context =>
                context.Set<SharedSubscriptionInvitation>().Select(invitation => invitation.SecretHash).SingleAsync(CancellationToken)
            )
        );
    }

    [Theory]
    [InlineData("""{"SubscriptionShareable.prodtest":false}""", ProductId)]
    [InlineData("{}", "prodWithoutSetting")]
    public async Task Invite_ProductNotShareable_IsRejected(string changedDefaults, string productId)
    {
        await using var api = await StartAsync(connectionString, changedDefaults);
        var subscriber = await SyncTestDevice.SignInAsync(api);
        await SubscribeAsync(api, subscriber, productId: productId);

        await subscriber.InviteToSubscriptionAsync().FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer);

        Assert.False((await subscriber.ReadSharedSubscriptionAsync()).MayInvite);
        Assert.Equal(0, await CountAsync<SharedSubscription>(api));
    }

    [Fact]
    public async Task Invite_PayerLocked_IsRejectedWhileEverythingElseOfThePayerGoesOn()
    {
        await using var api = await StartAsync(connectionString);
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        var (payer, members) = await SignInSharedAsync(api, memberCount: 1);
        var person = await SyncTestDevice.SignInAsync(api);
        await members[0].SyncShoppingAsync();
        var statusBefore = await AccountStatusSteps.ReadStatusAsync(api, members[0].AccountId);
        await admin.ChangeAccountLockAsync(payer.AccountId, isLocked: true).SucceedAsync();

        await payer.InviteToSubscriptionAsync().FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AccountLocked);

        var state = await payer.ReadSharedSubscriptionAsync();
        Assert.Equal(("payer", false), (state.Role, state.MayInvite));
        await members[0].SyncShoppingAsync();
        Assert.Equal(statusBefore?.Version, (await AccountStatusSteps.ReadStatusAsync(api, members[0].AccountId))?.Version);
        var overview = await payer.ReadSharedSubscriptionOverviewAsync();
        await payer.RevokeSubscriptionInvitationAsync(Assert.Single(overview.Invitations).InvitationId).SucceedAsync();
        await payer.RemoveSubscriptionMemberAsync(Assert.Single(overview.Members).MemberId).SucceedAsync();
        await admin.ChangeAccountLockAsync(payer.AccountId, isLocked: false).SucceedAsync();
        Assert.True((await payer.ReadSharedSubscriptionAsync()).MayInvite);
        await person.RequestJoinValidAsync((await payer.InviteToSubscriptionValidAsync()).GetSecret());
    }

    [Fact]
    public async Task PayerOperations_OfAnotherAccount_AreRejectedOrChangeNothing()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var invitation = await payer.InviteToSubscriptionValidAsync();
        var memberWithOwnSubscription = await SignInPayerAsync(api);
        await AddMemberAsync(payer, memberWithOwnSubscription, invitation.GetSecret());
        var otherPayer = await SignInPayerAsync(api);

        foreach (var device in new[] { await SyncTestDevice.SignInAsync(api), memberWithOwnSubscription })
        {
            await device.GetSharedSubscriptionOverviewAsync().FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer);
            await device.InviteToSubscriptionAsync().FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer);
            await device
                .RevokeSubscriptionInvitationAsync(invitation.InvitationId)
                .FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer);
        }

        await otherPayer.RevokeSubscriptionInvitationAsync(invitation.InvitationId).SucceedAsync();

        var state = await memberWithOwnSubscription.ReadSharedSubscriptionAsync();
        Assert.Equal(("member", payer.DisplayName, false), (state.Role, state.PayerName, state.MayInvite));
        Assert.Empty((await otherPayer.ReadSharedSubscriptionOverviewAsync()).Invitations);
        Assert.Equal(invitation.InvitationId, Assert.Single((await payer.ReadSharedSubscriptionOverviewAsync()).Invitations).InvitationId);
    }

    [Fact]
    public async Task Subscription_NoLongerActive_SuspendsTheInvitationsAndTheRightToInvite()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api, endDay: 2);
        var person = await SyncTestDevice.SignInAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        var inactiveFrom = RevenueCatSteps.Start.AddDays(2) + RevenueCatSteps.RenewalTolerance;
        api.TimeProvider.SetUtcNow(inactiveFrom - TimeSpan.FromMilliseconds(1));
        await person.PreviewSubscriptionAsync(secret).SucceedAsync();

        api.TimeProvider.SetUtcNow(inactiveFrom);

        await person.PreviewSubscriptionAsync(secret).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
        await payer.InviteToSubscriptionAsync().FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.NotSharedSubscriptionPayer);
        var state = await payer.ReadSharedSubscriptionAsync();
        Assert.Equal(("payer", payer.DisplayName, false), (state.Role, state.PayerName, state.MayInvite));

        await RenewSubscriptionAsync(api, payer);
        await person.PreviewSubscriptionAsync(secret).SucceedAsync();
    }

    [Fact]
    public async Task Preview_ValidInvitation_ShowsTheCurrentNameOfThePayerAndTheOwnStanding()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        await payer.SetDisplayNameAsync("Renamed payer").SucceedAsync();

        Assert.Equal(new SharedSubscriptionPreviewResponse("Renamed payer", "none"), await person.PreviewSubscriptionValidAsync(secret));
        Assert.Equal(new SharedSubscriptionPreviewResponse("Renamed payer", "payer"), await payer.PreviewSubscriptionValidAsync(secret));

        var state = await person.ReadSharedSubscriptionAsync();
        Assert.Equal(("none", null, false), (state.Role, state.PayerName, state.MayInvite));
        Assert.Equal("Renamed payer", (await payer.ReadSharedSubscriptionAsync()).PayerName);
    }

    [Theory]
    [InlineData(1)]
    [InlineData(5)]
    public async Task Preview_InvitationIsRevokedBetweenItsStatements_ReturnsInvitationNotFound(int statementsBefore)
    {
        var read = new InterruptedRead("billing.shared_subscription");
        await using var api = await StartAsync(connectionString, interceptor: read);
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        var invitation = await payer.InviteToSubscriptionValidAsync();
        read.Interruption = () => payer.RevokeSubscriptionInvitationAsync(invitation.InvitationId).SucceedAsync();
        read.StatementsUntilInterruption = statementsBefore;

        await person.PreviewSubscriptionAsync(invitation.GetSecret()).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);

        Assert.Equal(0, read.StatementsUntilInterruption);
    }

    [Theory]
    [InlineData("expired", HttpStatusCode.Gone, TestProblemTypes.InvitationExpired)]
    [InlineData("revoked", HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound)]
    [InlineData("unknown", HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound)]
    [InlineData("malformed", HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound)]
    [InlineData("invalidCharacter", HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound)]
    [InlineData("missing", HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest)]
    public async Task Invitation_NotValid_IsRejectedInPreviewAndRequest(string cause, HttpStatusCode statusCode, string problemType)
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        var invitation = await payer.InviteToSubscriptionValidAsync();
        var secret = invitation.GetSecret();
        switch (cause)
        {
            case "expired":
                api.TimeProvider.Advance(InvitationLifetime - TimeSpan.FromMilliseconds(1));
                await person.PreviewSubscriptionAsync(secret).SucceedAsync();
                api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
                Assert.Empty((await payer.ReadSharedSubscriptionOverviewAsync()).Invitations);
                break;
            case "revoked":
                await payer.RevokeSubscriptionInvitationAsync(invitation.InvitationId).SucceedAsync();
                await payer.RevokeSubscriptionInvitationAsync(invitation.InvitationId).SucceedAsync();
                Assert.Empty((await payer.ReadSharedSubscriptionOverviewAsync()).Invitations);
                break;
            case "unknown":
                secret = new string('A', secret.Length);
                break;
            case "malformed":
                secret = "short";
                break;
            case "invalidCharacter":
                secret = "!" + secret[1..];
                break;
            default:
                secret = null;
                break;
        }

        await person.PreviewSubscriptionAsync(secret).FailAsync(statusCode, problemType);
        await person.RequestJoinAsync(secret).FailAsync(statusCode, problemType);
        Assert.Equal(0, await CountAsync<SharedSubscriptionJoin>(api));
    }

    [Fact]
    public async Task Cleanup_ExpiredInvitation_IsRemovedAfterTheRetentionOfInvitationsToLists()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        await payer.InviteToSubscriptionValidAsync();

        api.TimeProvider.Advance(InvitationLifetime + EndedInvitationRetention);
        await RunCleanupAsync(api);
        Assert.Equal(1, await CountAsync<SharedSubscriptionInvitation>(api));

        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        await RunCleanupAsync(api);
        Assert.Equal(0, await CountAsync<SharedSubscriptionInvitation>(api));
        Assert.Equal("payer", (await payer.ReadSharedSubscriptionAsync()).Role);
    }

    [Fact]
    public async Task Requests_AboveTheLimit_AreRejected()
    {
        await using var api = await StartAsync(
            connectionString,
            configuration: new()
            {
                ["Sharing:RateLimits:InvitationsPerHour"] = "1",
                ["Sharing:RateLimits:InvitationUsesPerMinute"] = "1",
                ["Sharing:RateLimits:OperationsPerMinute"] = "1",
            }
        );
        var payer = await SignInPayerAsync(api);
        var invitation = await payer.InviteToSubscriptionValidAsync();
        await payer.ReadSharedSubscriptionAsync();
        await payer.PreviewSubscriptionValidAsync(invitation.GetSecret());

        await payer.InviteToSubscriptionAsync().FailAsync(HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        await payer.GetSharedSubscriptionOverviewAsync().FailAsync(HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        await payer
            .RevokeSubscriptionInvitationAsync(invitation.InvitationId)
            .FailAsync(HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        await payer.PreviewSubscriptionAsync(invitation.GetSecret()).FailAsync(HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        await payer.RequestJoinAsync(invitation.GetSecret()).FailAsync(HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        await payer.WithdrawJoinAsync(Guid.NewGuid()).FailAsync(HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        await payer.ApproveJoinAsync(Guid.NewGuid()).FailAsync(HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        await payer.DeclineJoinAsync(Guid.NewGuid()).FailAsync(HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        await payer.RemoveSubscriptionMemberAsync(Guid.NewGuid()).FailAsync(HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        await payer.LeaveSubscriptionAsync().FailAsync(HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        await payer.OfferListAsync(Guid.NewGuid()).FailAsync(HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        await payer.AcceptOfferAsync(Guid.NewGuid()).FailAsync(HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
        await payer.DeclineOfferAsync(Guid.NewGuid()).FailAsync(HttpStatusCode.TooManyRequests, TestProblemTypes.RateLimited);
    }

    [Fact]
    public async Task Invite_FirstInvitationsAtTheSameTime_OpenOneSharedSubscription()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);

        Task[] invitations;
        await using (await Administration.LockSharedSubscriptionMembersTableAsync())
        {
            invitations = [payer.InviteToSubscriptionAsync().SucceedAsync(), payer.InviteToSubscriptionAsync().SucceedAsync()];
            await Administration.WaitForLockWaitersAsync(2);
        }

        await Task.WhenAll(invitations);

        Assert.Equal(2, (await payer.ReadSharedSubscriptionOverviewAsync()).Invitations.Count);
        Assert.Equal((1, 1), (await CountAsync<SharedSubscription>(api), await CountAsync<SharedSubscriptionMember>(api)));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Invite_AnswerOfTheCommitIsLost_CreatesOneInvitation(bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await StartAsync(
            connectionString,
            configuration: new() { ["Database:MaxRetryDelay"] = "00:00:00.010" },
            interceptor: commits
        );
        var payer = await SignInPayerAsync(api);
        commits.CommitsUntilLoss = 1;

        var invitation = await payer.InviteToSubscriptionValidAsync();

        Assert.Equal(0, commits.CommitsUntilLoss);
        Assert.Equal(invitation.InvitationId, Assert.Single((await payer.ReadSharedSubscriptionOverviewAsync()).Invitations).InvitationId);
        await payer.PreviewSubscriptionAsync(invitation.GetSecret()).SucceedAsync();
    }

    [Fact]
    public async Task Invite_AccountRowLockedTooLong_IsUnavailable()
    {
        await using var api = await StartAsync(
            connectionString,
            configuration: new() { ["Sync:LockTimeout"] = "00:00:01", ["Database:MaxRetryDelay"] = "00:00:00.010" }
        );
        var payer = await SignInPayerAsync(api);

        await using (await Administration.BeginUserDeletionAsync(payer.AccountId))
        {
            await payer.InviteToSubscriptionAsync().FailAsync(HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        }

        Assert.Equal(0, await CountAsync<SharedSubscription>(api));
    }

    [Theory]
    [InlineData(true)]
    [InlineData(false)]
    public async Task Invite_WhileTheAccountIsDeleted_ReturnsAccountGone(bool isOnlyMarked)
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);

        var deletion = isOnlyMarked
            ? await Administration.BeginUserDeletionMarkerAsync(payer.AccountId)
            : await Administration.BeginUserDeletionAsync(payer.AccountId);
        var invitation = payer.InviteToSubscriptionAsync();
        await Administration.WaitForLockWaitersAsync(1);
        await deletion.CommitAsync();
        await deletion.DisposeAsync();

        await invitation.FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        Assert.Equal(0, await CountAsync<SharedSubscription>(api));
    }

    [Fact]
    public async Task DeleteAccount_OfThePayer_TakesTheSharedSubscriptionAndItsInvitationsAlong()
    {
        await using var api = await StartAsync(connectionString);
        var payer = await SignInPayerAsync(api);
        var person = await SyncTestDevice.SignInAsync(api);
        var secret = (await payer.InviteToSubscriptionValidAsync()).GetSecret();
        api.AuthService.ResponseStatusCode = HttpStatusCode.InternalServerError;
        Assert.Equal(HttpStatusCode.BadGateway, await api.DeleteMeAsync(payer.AuthUserId));

        await payer.SendAuthorizedAsync(HttpMethod.Get, SharedSubscriptionRequests.Path).FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await payer.GetSharedSubscriptionOverviewAsync().FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await payer.InviteToSubscriptionAsync().FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await payer.RevokeSubscriptionInvitationAsync(Guid.NewGuid()).FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await payer.PreviewSubscriptionAsync(secret).FailAsync(HttpStatusCode.Gone, TestProblemTypes.AccountGone);

        api.AuthService.ResponseStatusCode = HttpStatusCode.NoContent;
        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(payer.AuthUserId));

        Assert.Equal(
            (0, 0, 0),
            (
                await CountAsync<SharedSubscription>(api),
                await CountAsync<SharedSubscriptionMember>(api),
                await CountAsync<SharedSubscriptionInvitation>(api)
            )
        );
        await person.PreviewSubscriptionAsync(secret).FailAsync(HttpStatusCode.NotFound, TestProblemTypes.InvitationNotFound);
    }
}
