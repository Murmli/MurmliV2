using System.Net;
using System.Text.Json;
using System.Text.Json.Nodes;
using Microsoft.Extensions.Time.Testing;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data.Accounts;
using Murmli.Backend.Sync.Protocol;
using OpenTelemetry.Logs;
using static Murmli.Backend.Api.Tests.Infrastructure.AccountStatusSteps;

namespace Murmli.Backend.Api.Tests.Accounts;

public class AccountStatusTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const int StartingCredits = 4711;

    private static readonly TimeSpan DepletionTolerance = TimeSpan.FromMinutes(45);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task FirstSync_NewAccount_DeliversStatusTogetherWithThePersonalScope()
    {
        await using var api = await StartAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        var response = await device.SyncAsync(DataTypes, []);

        var record = Assert.Single(Assert.Single(response.Scopes).Records);
        Assert.Equal((SyncTestDevice.AccountStatusDataType, device.PersonalScopeId), (record.DataType, record.Id));
        Assert.Equal(
            ["mayWrite", "mayShare", "mayTakeOverOwnership", "reason", "refundLocked", "aiLocked", "locked", "aiPaused"],
            record.Fields.EnumerateObject().Select(field => field.Name)
        );
        Assert.Equal(("credits", false), (record.Fields.GetProperty("reason").GetString(), record.Fields.GetProperty("refundLocked").GetBoolean()));
        Assert.All((string[])["aiLocked", "locked", "aiPaused"], field => Assert.False(record.Fields.GetProperty(field).GetBoolean()));
    }

    [Fact]
    public async Task UnchangedSync_PersonalScopeOlderThanTheStatus_WritesAndDeliversIt()
    {
        await using var api = await StartAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await device.SyncAsync(DataTypes, []);
        await new DatabaseAdministration(connectionString).RemoveAccountStatusAsync(device.PersonalScopeId);

        var response = await device.SyncAsync(DataTypes, []);

        Assert.Equal("credits", Assert.Single(Assert.Single(response.Scopes).Records).Fields.GetProperty("reason").GetString());
        Assert.Empty((await device.SyncAsync(DataTypes, [])).Scopes);
    }

    [Theory]
    [InlineData("debit", "credits", "none")]
    [InlineData("reversal", "none", "credits")]
    [InlineData("grant", "none", "credits")]
    [InlineData("credit", "none", "credits")]
    [InlineData("deduction", "credits", "none")]
    [InlineData("expiry", "credits", "none")]
    [InlineData("subscriptionStart", "none", "subscription")]
    [InlineData("subscriptionEnd", "subscription", "none")]
    [InlineData("refundLock", "subscription", null)]
    [InlineData("refundLockLifted", null, "subscription")]
    [InlineData("aiLock", "credits", "credits")]
    [InlineData("aiLockLifted", "credits", "credits")]
    [InlineData("accountLock", "credits", "credits")]
    [InlineData("accountLockLifted", "credits", "credits")]
    public async Task Change_WithoutRequestOfTheAccount_RewritesStatusOnceAndNudgesItsDevices(string change, string? reasonBefore, string? reasonAfter)
    {
        await using var api = await StartAsync(depletionTolerance: "00:00:00", background: true);
        var device = await SyncTestDevice.SignInAsync(api);
        var accountId = device.AccountId;
        await PrepareAsync(api, device, change);
        await HandleChangesAsync(api);
        var before = Assert.IsType<AccountStatus>(await ReadStatusAsync(api, accountId));
        await using var recorder = await LiveNotificationRecorder.StartAsync(connectionString);

        await ExecuteAsync(api, device, change);
        await HandleChangesAsync(api);

        var after = Assert.IsType<AccountStatus>(await ReadStatusAsync(api, accountId));
        Assert.Equal(
            (reasonBefore, reasonAfter),
            (before.IsRefundLocked ? null : before.Reason, after.IsRefundLocked ? null : after.Reason)
        );
        Assert.Equal((change == "refundLockLifted", change == "refundLock"), (before.IsRefundLocked, after.IsRefundLocked));
        Assert.Equal((change == "aiLockLifted", change == "aiLock"), (before.IsAiLocked, after.IsAiLocked));
        Assert.Equal((change == "accountLockLifted", change == "accountLock"), (before.IsLocked, after.IsLocked));
        Assert.Equal(before.Version + 1, after.Version);
        var nudge = Assert.Single(await recorder.ReadCommittedAsync(notification => notification.AccountIds.Contains(accountId)));
        Assert.Null(nudge.OriginDeviceId);
    }

    // RevenueCat can go on reporting access after the end of the period, so the stored state stays the same
    [Fact]
    public async Task Reconciliation_SubscriptionEndedByTimeOnly_RewritesStatus()
    {
        await using var api = await StartAsync(depletionTolerance: "00:00:00", background: true);
        var device = await SyncTestDevice.SignInAsync(api);
        api.RevenueCat.SetSubscriptions(device.AccountId, RevenueCatSteps.CreateSubscription("sub1", 0, 30));
        await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
        await CreditSteps.DebitAsync(api, device.AccountId, "debit", await CreditSteps.GetBalanceAsync(api, device.AccountId));
        await HandleChangesAsync(api);
        var before = Assert.IsType<AccountStatus>(await ReadStatusAsync(api, device.AccountId));
        api.TimeProvider.SetUtcNow(RevenueCatSteps.Start.AddDays(30) + 2 * RevenueCatSteps.RenewalTolerance);

        await RevenueCatSteps.RunAsync(api);
        await HandleChangesAsync(api);

        var after = Assert.IsType<AccountStatus>(await ReadStatusAsync(api, device.AccountId));
        Assert.Equal(("subscription", "none"), (before.Reason, after.Reason));
        Assert.NotEqual(before.MayWrite, after.MayWrite);
        Assert.NotEqual(before.MayShare, after.MayShare);
        Assert.NotEqual(before.MayTakeOverOwnership, after.MayTakeOverOwnership);
    }

    [Fact]
    public async Task Transfer_BetweenAccounts_RewritesBothStatuses()
    {
        await using var api = await StartAsync(depletionTolerance: "00:00:00", background: true);
        var previous = await SyncTestDevice.SignInAsync(api);
        var next = await SyncTestDevice.SignInAsync(api);
        api.RevenueCat.SetSubscriptions(previous.AccountId, RevenueCatSteps.CreateSubscription("sub1", 0, 30));
        await RevenueCatSteps.RefreshAsync(api, previous.AuthUserId);
        await HandleChangesAsync(api);
        api.RevenueCat.SetSubscriptions(previous.AccountId);
        api.RevenueCat.SetSubscriptions(next.AccountId, RevenueCatSteps.CreateSubscription("sub1", 0, 30));
        await using var recorder = await LiveNotificationRecorder.StartAsync(connectionString);
        await RevenueCatSteps.SendEventAsync(
            api,
            RevenueCatSteps.CreateEvent(
                "event1",
                "TRANSFER",
                ("transferred_from", new JsonArray(previous.AccountId.ToString())),
                ("transferred_to", new JsonArray(next.AccountId.ToString()))
            )
        );

        await RevenueCatSteps.RunAsync(api);
        await HandleChangesAsync(api);

        Assert.Equal(
            ("credits", "subscription"),
            ((await ReadStoredReasonAsync(api, previous.AccountId)).Reason, (await ReadStoredReasonAsync(api, next.AccountId)).Reason)
        );
        var nudged = (await recorder.ReadCommittedAsync(_ => true)).SelectMany(notification => notification.AccountIds);
        Assert.Equal(new[] { previous.AccountId, next.AccountId }.Order(), nudged.Order());
    }

    [Fact]
    public async Task Change_ThatChangesNoAnswer_WritesNothing()
    {
        await using var api = await StartAsync(background: true);
        var device = await SyncTestDevice.SignInAsync(api);
        var before = Assert.IsType<AccountStatus>(await ReadStatusAsync(api, device.AccountId));
        await using var recorder = await LiveNotificationRecorder.StartAsync(connectionString);

        await CreditSteps.DebitAsync(api, device.AccountId, "small", 1);
        Assert.Equal(0, await CountOpenChangesAsync(api));
        await CreditSteps.DebitAsync(api, device.AccountId, "rest", StartingCredits);
        await CreditSteps.GrantAsync(api, device.AccountId, "grant", 30);
        Assert.Equal(1, await CountOpenChangesAsync(api));
        await HandleChangesAsync(api);

        Assert.Equal(before.Version, (await ReadStatusAsync(api, device.AccountId))?.Version);
        Assert.Empty(await recorder.ReadCommittedAsync(notification => notification.AccountIds.Contains(device.AccountId)));
    }

    // The booking books the expiry as well, so the reason is the same before and after it
    [Fact]
    public async Task Grant_StatusAlreadyShowsAnExpiryThatIsNotBooked_RewritesStatus()
    {
        await using var api = await StartAsync(depletionTolerance: "00:00:00", background: true);
        var device = await SyncTestDevice.SignInAsync(api);
        await PrepareAsync(api, device, "expiry");
        api.TimeProvider.SetUtcNow(RevenueCatSteps.Start.AddDays(10));
        Assert.Equal("none", await SyncReasonAsync(device));

        await CreditSteps.GrantAsync(api, device.AccountId, "grant", 40);
        await HandleChangesAsync(api);

        Assert.Equal("credits", (await ReadStoredReasonAsync(api, device.AccountId)).Reason);
    }

    [Fact]
    public async Task Change_StatusOfOneAccountFails_RewritesTheOthersAndCatchesUp()
    {
        var interruption = new LogRecordSignal("AccountStatusInterrupted");
        await using var api = await StartAsync(depletionTolerance: "00:00:00", background: true, logRecords: interruption);
        var failing = await SyncTestDevice.SignInAsync(api);
        var other = await SyncTestDevice.SignInAsync(api);
        var administration = new DatabaseAdministration(connectionString);
        await administration.FailWritesAsync("accounts.statuses", "UPDATE", $"NEW.id = '{failing.PersonalScopeId}'", "22000");
        await CreditSteps.DebitAsync(api, failing.AccountId, "debit", StartingCredits);
        await CreditSteps.DebitAsync(api, other.AccountId, "debit", StartingCredits);

        await api.WaitUntilAsync(async () => interruption.IsRaised && await CountOpenChangesAsync(api) == 1);

        Assert.Equal("none", (await ReadStoredReasonAsync(api, other.AccountId)).Reason);
        Assert.Equal("credits", (await ReadStoredReasonAsync(api, failing.AccountId)).Reason);
        await administration.StopFailingWritesAsync();
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        await HandleChangesAsync(api);
        Assert.Equal("none", (await ReadStoredReasonAsync(api, failing.AccountId)).Reason);
    }

    [Fact]
    public async Task Change_HandledByAnInstanceWhoseClockIsBehind_RewritesStatus()
    {
        await using var api = await StartAsync(depletionTolerance: "00:00:00");
        api.TimeProvider.Advance(TimeSpan.FromSeconds(1));
        var device = await SyncTestDevice.SignInAsync(api);
        await CreditSteps.DebitAsync(api, device.AccountId, "debit", StartingCredits);

        await using var behind = await StartAsync(
            depletionTolerance: "00:00:00",
            background: true,
            timeProvider: new FakeTimeProvider(api.TimeProvider.GetUtcNow() - TimeSpan.FromMilliseconds(500))
        );
        await behind.WaitUntilAsync(async () => await CountOpenChangesAsync(api) == 0, TimeSpan.Zero);

        Assert.Equal("none", (await ReadStoredReasonAsync(api, device.AccountId)).Reason);
    }

    [Fact]
    public async Task Sync_ChangeCommittedWhileTheRewriteWaits_WritesTheNewestAnswerAndUsesItForTheCommands()
    {
        await using var api = await StartAsync(depletionTolerance: "00:00:00");
        var device = await SyncTestDevice.SignInAsync(api);
        await CreditSteps.DebitAsync(api, device.AccountId, "debit", StartingCredits);
        var administration = new DatabaseAdministration(connectionString);
        await using var held = await administration.LockScopeRowAsync(device.PersonalScopeId);
        // The newest answer equals the stored status, so only a full state delivers it
        device.Token = null;
        var sync = device.SyncAsync(
            [.. DataTypes, "testNote"],
            [device.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "note")]
        );
        await administration.WaitForLockWaitersAsync(1);

        await CreditSteps.GrantAsync(api, device.AccountId, "grant", 30);
        await held.CommitAsync();

        AssertResultFollowsTheStatus(await sync);
        Assert.Equal("credits", (await ReadStoredReasonAsync(api, device.AccountId)).Reason);
    }

    [Fact]
    public async Task Change_CommittedWhileTheStatusIsRewritten_IsNotLost()
    {
        await using var api = await StartAsync(depletionTolerance: "00:00:00", background: true);
        var device = await SyncTestDevice.SignInAsync(api);
        var administration = new DatabaseAdministration(connectionString);
        // The rewrite has already read the balance when it waits for this row
        await using var held = await administration.LockAccountStatusRowAsync(device.PersonalScopeId);
        await CreditSteps.DebitAsync(api, device.AccountId, "debit", StartingCredits);
        api.TimeProvider.Advance(TimeSpan.FromSeconds(2));
        await administration.WaitForLockWaitersAsync(1);

        await CreditSteps.GrantAsync(api, device.AccountId, "grant", 30);
        await held.CommitAsync();
        await HandleChangesAsync(api);

        Assert.Equal("credits", (await ReadStoredReasonAsync(api, device.AccountId)).Reason);
    }

    [Theory]
    [InlineData("subscription")]
    [InlineData("credits")]
    public async Task Sync_AnswerChangedByTimeOnly_RewritesStatusBeforeTheCommands(string reasonBefore)
    {
        await using var api = await StartAsync(depletionTolerance: "00:00:00");
        var device = await SyncTestDevice.SignInAsync(api);
        await CreditSteps.ExpireStartingCreditsAsync(api, device.AccountId);
        TimeSpan lastingFor;
        if (reasonBefore == "subscription")
        {
            api.RevenueCat.SetSubscriptions(device.AccountId, RevenueCatSteps.CreateSubscription("sub1", 0, 30));
            await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
            lastingFor = TimeSpan.FromDays(30) + RevenueCatSteps.RenewalTolerance;
        }
        else
        {
            await CreditSteps.GrantAsync(api, device.AccountId, "grant", 30, RevenueCatSteps.Start.AddDays(10));
            lastingFor = TimeSpan.FromDays(10);
        }

        api.TimeProvider.SetUtcNow(RevenueCatSteps.Start + lastingFor - TimeSpan.FromMilliseconds(1));
        device.Token = null;
        var last = await device.SyncAsync(
            [.. DataTypes, "testNote"],
            [device.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "last")]
        );
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));

        var response = await device.SyncAsync(
            [.. DataTypes, "testNote"],
            [device.CreateNote(Guid.NewGuid(), api.TimeProvider.GetUtcNow(), "too late")]
        );

        Assert.Equal((reasonBefore, "none"), (GetReason(last), GetReason(response)));
        Assert.NotEqual(GetMayWrite(last), GetMayWrite(response));
        Assert.All([last, response], AssertResultFollowsTheStatus);
        Assert.Empty((await device.SyncAsync(DataTypes, [])).Scopes);
    }

    [Theory]
    [InlineData("RenewalTolerance")]
    [InlineData("DepletionTolerance")]
    public async Task Sync_ToleranceChangedInTheSettings_RewritesStatus(string setting)
    {
        await using var api = await StartAsync(cacheDuration: "00:00:01");
        var device = await SyncTestDevice.SignInAsync(api);
        if (setting == "RenewalTolerance")
        {
            await CreditSteps.ExpireStartingCreditsAsync(api, device.AccountId);
            api.RevenueCat.SetSubscriptions(device.AccountId, RevenueCatSteps.CreateSubscription("sub1", 0, 30));
            await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
            api.TimeProvider.SetUtcNow(RevenueCatSteps.Start.AddDays(30).AddMinutes(60));
        }
        else
        {
            await CreditSteps.DebitAsync(api, device.AccountId, "debit", StartingCredits);
            api.TimeProvider.Advance(TimeSpan.FromMinutes(30));
        }

        var reasonBefore = await SyncReasonAsync(device);
        await new DatabaseAdministration(connectionString).ChangeBillingSettingAsync(setting, "00:20:00");
        await Task.Delay(TimeSpan.FromSeconds(1.1), TestContext.Current.CancellationToken);

        Assert.Equal((setting == "RenewalTolerance" ? "subscription" : "credits", "none"), (reasonBefore, await SyncReasonAsync(device)));
    }

    [Theory]
    [InlineData("debit")]
    [InlineData("bookedExpiry")]
    [InlineData("unbookedExpiry")]
    public async Task Depletion_KeepsTheReasonForTheTolerance(string cause)
    {
        await using var api = await StartAsync();
        var device = await SyncTestDevice.SignInAsync(api);
        var depletedAt = RevenueCatSteps.Start.AddDays(10);
        if (cause == "debit")
        {
            api.TimeProvider.SetUtcNow(depletedAt);
            // Below 0, and a further debit is refused without moving the time of the depletion
            await CreditSteps.DebitAsync(api, device.AccountId, "debit", StartingCredits + 5);
            api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
            Assert.Equal(CreditDebitResult.NotCovered, await CreditSteps.DebitAsync(api, device.AccountId, "refused", 1));
        }
        else
        {
            await CreditSteps.ExpireStartingCreditsAsync(api, device.AccountId);
            await CreditSteps.GrantAsync(api, device.AccountId, "earlier", 20, depletedAt.AddDays(-1));
            await CreditSteps.GrantAsync(api, device.AccountId, "later", 30, depletedAt);
            api.TimeProvider.SetUtcNow(depletedAt.AddMinutes(30));
            if (cause == "bookedExpiry")
            {
                Assert.Equal(0, await CreditSteps.GetBalanceAsync(api, device.AccountId));
            }
        }

        api.TimeProvider.SetUtcNow(depletedAt + DepletionTolerance - TimeSpan.FromMilliseconds(1));
        var reasonAtTheEnd = await SyncReasonAsync(device);
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));

        Assert.Equal(("credits", "none"), (reasonAtTheEnd, await SyncReasonAsync(device)));
    }

    [Fact]
    public async Task Depletion_WithoutTolerance_ChangesTheReasonAtOnce()
    {
        await using var api = await StartAsync(depletionTolerance: "00:00:00");
        var device = await SyncTestDevice.SignInAsync(api);
        await CreditSteps.DebitAsync(api, device.AccountId, "debit", StartingCredits);

        Assert.Equal("none", await SyncReasonAsync(device));
    }

    [Fact]
    public async Task RefundLock_DuringTheTolerances_AppliesAtOnce()
    {
        await using var api = await StartAsync();
        var device = await SyncTestDevice.SignInAsync(api);
        await PrepareAsync(api, device, "refundLock");
        Assert.Equal("subscription", await SyncReasonAsync(device));

        await ExecuteAsync(api, device, "refundLock");

        Assert.NotEqual("subscription", await SyncReasonAsync(device));
        Assert.True((await ReadStoredReasonAsync(api, device.AccountId)).IsRefundLocked);
    }

    [Fact]
    public async Task RefundLock_AnotherSubscriptionActive_StillApplies()
    {
        await using var api = await StartAsync();
        var device = await SyncTestDevice.SignInAsync(api);
        await PrepareAsync(api, device, "refundLock");
        await ExecuteAsync(api, device, "refundLock");
        api.RevenueCat.SetSubscriptions(
            device.AccountId,
            RevenueCatSteps.CreateExpiredSubscription("sub1", 0, 30),
            RevenueCatSteps.CreateSubscription("sub2", 0, 30, "trialing")
        );

        await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);

        Assert.Contains(await RevenueCatSteps.ReadSubscriptionsAsync(api), subscription => subscription.ActiveUntil > api.TimeProvider.GetUtcNow());
        Assert.NotEqual("subscription", await SyncReasonAsync(device));
        Assert.True((await ReadStoredReasonAsync(api, device.AccountId)).IsRefundLocked);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task Subscription_ProductWithoutQuota_HasTheSameReason(bool hasEntryWithoutDefault)
    {
        await using var api = await StartAsync();
        var device = await SyncTestDevice.SignInAsync(api);
        if (hasEntryWithoutDefault)
        {
            await new DatabaseAdministration(connectionString).AddBillingSettingAsync("SubscriptionQuota.prodmissing", "5");
        }

        var subscription = RevenueCatSteps.CreateSubscription("sub1", 0, 30);
        subscription["product_id"] = "prodmissing";
        api.RevenueCat.SetSubscriptions(device.AccountId, subscription);
        await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);

        Assert.Equal("subscription", await SyncReasonAsync(device));
    }

    [Fact]
    public async Task AccountWithoutBalance_HasReasonNone()
    {
        await using var api = await StartAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await new DatabaseAdministration(connectionString).RemoveCreditBalanceAsync(device.AccountId);

        Assert.Equal("none", await SyncReasonAsync(device));
    }

    [Theory]
    [InlineData("aiLocked", true)]
    [InlineData("aiLocked", false)]
    [InlineData("locked", true)]
    [InlineData("locked", false)]
    [InlineData("aiPaused", true)]
    [InlineData("aiPaused", false)]
    public async Task LockOrPause_SetAndLifted_ArrivesWithTheNextSyncWithoutItsReasonAndAuthor(string field, bool hasBalance)
    {
        const string reason = "sentinel reason 4711";
        await using var api = await StartAsync();
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        await admin.SetDisplayNameAsync("Sentinel Nightingale").SucceedAsync();
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);
        if (!hasBalance)
        {
            await new DatabaseAdministration(connectionString).RemoveCreditBalanceAsync(device.AccountId);
        }

        var before = GetStatus(await device.SyncAsync(DataTypes, []));
        await ChangeAsync(isSet: true);
        var changed = GetStatus(await device.SyncAsync(DataTypes, []));
        await ChangeAsync(isSet: false);
        var lifted = GetStatus(await device.SyncAsync(DataTypes, []));

        Assert.Equal(hasBalance ? "credits" : "none", before.GetProperty("reason").GetString());
        var expected = JsonSerializer.SerializeToNode(before)!.AsObject();
        expected[field] = true;
        if (field == "locked")
        {
            expected["mayWrite"] = false;
        }

        Assert.Equal(expected.ToJsonString(), changed.GetRawText());
        Assert.Equal(before.GetRawText(), lifted.GetRawText());
        Assert.NotEmpty(device.ResponseBodies);
        Assert.All(
            (string[])[reason, "Sentinel Nightingale", admin.AccountId.ToString()],
            secret => Assert.All(device.ResponseBodies, body => Assert.DoesNotContain(secret, body, StringComparison.OrdinalIgnoreCase))
        );

        Task ChangeAsync(bool isSet) =>
            (
                field switch
                {
                    "aiLocked" => admin.ChangeAiLockAsync(device.AccountId, isSet, reason),
                    "locked" => admin.ChangeAccountLockAsync(device.AccountId, isSet, reason),
                    "aiPaused" => admin.ChangeAiPauseAsync(isSet, reason),
                    _ => throw new ArgumentOutOfRangeException(nameof(field), field, "The theory has no field with this name."),
                }
            ).SucceedAsync();
    }

    [Fact]
    public async Task Pause_AccountsThatDoNotSync_KeepTheirStatusWithoutANudge()
    {
        await using var api = await StartAsync(background: true);
        await using var second = await StartAsync(timeProvider: api.TimeProvider);
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        var syncing = await SyncTestDevice.SignInAsync(api);
        var idle = await SyncTestDevice.SignInAsync(api);
        var before = (Syncing: await ReadVersionAsync(syncing), Idle: await ReadVersionAsync(idle));
        await using var recorder = await LiveNotificationRecorder.StartAsync(connectionString);

        await admin.ChangeAiPauseAsync(isPaused: true).SucceedAsync();
        await HandleChangesAsync(api);
        SyncResponse[] responses =
        [
            await syncing.OtherDevice().SyncAsync(DataTypes, []),
            await syncing.OtherDevice(second).SyncAsync(DataTypes, []),
        ];

        Assert.All(responses, response => Assert.True(GetStatus(response).GetProperty("aiPaused").GetBoolean()));
        Assert.Equal((before.Syncing + 1, before.Idle), (await ReadVersionAsync(syncing), await ReadVersionAsync(idle)));
        Assert.DoesNotContain(await recorder.ReadCommittedAsync(_ => true), notification => notification.AccountIds.Contains(idle.AccountId));

        async Task<long> ReadVersionAsync(SyncTestDevice device) =>
            Assert.IsType<AccountStatus>(await ReadStatusAsync(api, device.AccountId)).Version;
    }

    [Fact]
    public async Task ConcurrentBookingsRewritesAndRequests_EndWithTheRightStatusWithoutDeadlock()
    {
        var logRecords = new List<LogRecord>();
        await using (var api = await StartAsync(depletionTolerance: "00:00:00", background: true, logRecords: logRecords))
        {
            await using var second = await StartAsync(depletionTolerance: "00:00:00", background: true, timeProvider: api.TimeProvider);
            var devices = await Task.WhenAll(Enumerable.Range(0, 5).Select(_ => SyncTestDevice.SignInAsync(api)));
            using var stopping = new CancellationTokenSource();
            var clock = Task.Run(async () =>
            {
                while (!stopping.IsCancellationRequested)
                {
                    api.TimeProvider.Advance(TimeSpan.FromSeconds(2));
                    await Task.Delay(5, TestContext.Current.CancellationToken);
                }
            }, TestContext.Current.CancellationToken);
            var random = new Random(133);
            var seeds = devices.Select(_ => random.Next()).ToArray();
            await Task.WhenAll(
                devices.SelectMany(
                    (device, index) =>
                        new[]
                        {
                            BookRandomlyAsync(api, device, new Random(seeds[index]), 60),
                            BookRandomlyAsync(second, device, new Random(seeds[index] + 1), 60),
                            SyncRandomlyAsync(device.OtherDevice(), 60),
                            SyncRandomlyAsync(device.OtherDevice(second), 60),
                        }
                )
            );
            await stopping.CancelAsync();
            await clock;
            await HandleChangesAsync(api);

            foreach (var device in devices)
            {
                var balance = await CreditSteps.GetBalanceAsync(api, device.AccountId);
                Assert.Equal((balance > 0 ? "credits" : "none", false), await ReadStoredReasonAsync(api, device.AccountId));
            }
        }

        // Stopping the host can cancel a commit, which EF Core logs as an error
        var problems = logRecords
            .Where(logRecord => logRecord.Exception is not (null or OperationCanceledException))
            .Select(TestTelemetry.Describe)
            .ToList();
        Assert.True(problems.Count == 0, string.Join('\n', problems.Take(3)));
    }

    [Fact]
    public async Task Change_AccountBeingDeleted_WritesNoStatus()
    {
        await using var api = await StartAsync(depletionTolerance: "00:00:00", background: true);
        var device = await SyncTestDevice.SignInAsync(api);
        var before = await ReadStatusAsync(api, device.AccountId);
        api.AuthService.ResponseStatusCode = HttpStatusCode.InternalServerError;
        await api.DeleteMeAsync(device.AuthUserId);

        await CreditSteps.DebitAsync(api, device.AccountId, "debit", StartingCredits);
        await HandleChangesAsync(api);

        Assert.Equal(before?.Version, (await ReadStatusAsync(api, device.AccountId))?.Version);
    }

    private static async Task BookRandomlyAsync(ApiHost api, SyncTestDevice device, Random random, int count)
    {
        for (var step = 0; step < count; step++)
        {
            var name = Guid.NewGuid().ToString("N");
            switch (random.Next(4))
            {
                case 0:
                    await CreditSteps.GrantAsync(api, device.AccountId, name, random.Next(1, 2000));
                    break;
                case 1:
                    await CreditSteps.DebitAsync(api, device.AccountId, name, random.Next(1000, 5000));
                    break;
                case 2:
                    await CreditSteps.DebitAsync(api, device.AccountId, name, 5000);
                    await CreditSteps.ReverseAsync(api, device.AccountId, name);
                    break;
                default:
                    await CreditSteps.GrantAsync(api, device.AccountId, name, 100, api.TimeProvider.GetUtcNow().AddMilliseconds(random.Next(1, 5000)));
                    await CreditSteps.GetBalanceAsync(api, device.AccountId);
                    break;
            }
        }
    }

    private static async Task SyncRandomlyAsync(SyncTestDevice device, int count)
    {
        for (var step = 0; step < count; step++)
        {
            await device.SyncAsync(DataTypes, []);
        }
    }

    private static void AssertResultFollowsTheStatus(SyncResponse response) =>
        Assert.Equal(GetMayWrite(response) ? null : "accountMayNotWrite", Assert.Single(response.Results).Reason);

    private static bool GetMayWrite(SyncResponse response) => GetStatus(response).GetProperty("mayWrite").GetBoolean();

    private static string? GetReason(SyncResponse response) => GetStatus(response).GetProperty("reason").GetString();

    private static JsonElement GetStatus(SyncResponse response) =>
        response.Scopes.SelectMany(scope => scope.Records).Single(record => record.DataType == SyncTestDevice.AccountStatusDataType).Fields;

    private async Task PrepareAsync(ApiHost api, SyncTestDevice device, string change)
    {
        switch (change)
        {
            case "reversal" or "grant" or "credit" or "subscriptionStart":
                await CreditSteps.DebitAsync(api, device.AccountId, "debit", StartingCredits);
                break;
            case "expiry":
                await CreditSteps.ExpireStartingCreditsAsync(api, device.AccountId);
                await CreditSteps.GrantAsync(api, device.AccountId, "expiring", 30, RevenueCatSteps.Start.AddDays(10));
                break;
            case "subscriptionEnd" or "refundLock" or "refundLockLifted":
                api.RevenueCat.SetSubscriptions(device.AccountId, RevenueCatSteps.CreateSubscription("sub1", 0, 30));
                await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
                await CreditSteps.DebitAsync(api, device.AccountId, "debit", 1);
                if (change == "refundLockLifted")
                {
                    await ExecuteAsync(api, device, "refundLock");
                }

                break;
            case "aiLockLifted":
                await ExecuteAsync(api, device, "aiLock");
                break;
            case "accountLockLifted":
                await ExecuteAsync(api, device, "accountLock");
                break;
        }
    }

    private async Task ExecuteAsync(ApiHost api, SyncTestDevice device, string change)
    {
        switch (change)
        {
            case "debit":
                await CreditSteps.DebitAsync(api, device.AccountId, "debit", StartingCredits + 5);
                break;
            case "reversal":
                await CreditSteps.ReverseAsync(api, device.AccountId, "debit");
                break;
            case "grant":
                await CreditSteps.GrantAsync(api, device.AccountId, "grant", 30);
                break;
            case "credit":
                await CreditSteps.CorrectAsync(api, device.AccountId, "credit", 30);
                break;
            case "deduction":
                await CreditSteps.CorrectAsync(api, device.AccountId, "deduction", -StartingCredits);
                break;
            case "expiry":
                api.TimeProvider.SetUtcNow(RevenueCatSteps.Start.AddDays(10));
                await CreditSteps.GetBalanceAsync(api, device.AccountId);
                break;
            case "subscriptionStart":
                api.RevenueCat.SetSubscriptions(device.AccountId, RevenueCatSteps.CreateSubscription("sub1", 0, 30));
                await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
                break;
            case "subscriptionEnd":
                api.TimeProvider.SetUtcNow(RevenueCatSteps.Start.AddDays(30));
                api.RevenueCat.SetSubscriptions(device.AccountId, RevenueCatSteps.CreateExpiredSubscription("sub1", 0, 30));
                await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
                break;
            case "refundLock":
                api.RevenueCat.SetSubscriptions(device.AccountId, RevenueCatSteps.CreateExpiredSubscription("sub1", 0, 30));
                await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
                break;
            case "refundLockLifted":
                api.RevenueCat.SetSubscriptions(
                    device.AccountId,
                    RevenueCatSteps.CreateExpiredSubscription("sub1", 0, 30),
                    RevenueCatSteps.CreateSubscription("sub2", 0, 30)
                );
                await RevenueCatSteps.RefreshAsync(api, device.AuthUserId);
                break;
            case "aiLock" or "aiLockLifted":
                await (await AdminSettingSteps.SignInAdminAsync(api, connectionString))
                    .ChangeAiLockAsync(device.AccountId, change == "aiLock")
                    .SucceedAsync();
                break;
            case "accountLock" or "accountLockLifted":
                await (await AdminSettingSteps.SignInAdminAsync(api, connectionString))
                    .ChangeAccountLockAsync(device.AccountId, change == "accountLock")
                    .SucceedAsync();
                break;
            default:
                throw new ArgumentOutOfRangeException(nameof(change), change, "The theory has no change with this name.");
        }
    }

    private Task<ApiHost> StartAsync(
        string? depletionTolerance = null,
        bool background = false,
        string? cacheDuration = null,
        ICollection<LogRecord>? logRecords = null,
        FakeTimeProvider? timeProvider = null
    ) =>
        ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?>
            {
                ["Billing:Defaults"] = depletionTolerance is null
                    ? ApiHost.BillingDefaults
                    : BillingDefaultsJson.With($$"""{"DepletionTolerance":"{{depletionTolerance}}"}"""),
                ["AccountStatus:BackgroundEnabled"] = background.ToString(),
                ["Billing:SettingsCacheDuration"] = cacheDuration ?? "00:01:00",
            },
            logRecords: logRecords,
            testDataTypes: true,
            usesRealAccountAccess: true,
            timeProvider: timeProvider
        );
}
