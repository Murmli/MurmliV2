using System.Net;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Api.Tests.Admin;

public class AdminChangeLogEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string OldTolerance = "01:30:00";

    private static readonly DateTimeOffset Start = ApiHost.ClockStart;

    private static readonly string[] AreasOfTheNewestChangeFirst =
    [
        "minimumAppVersion",
        "creditCorrections",
        "accountLock",
        "aiLock",
        "adminRole",
        "aiPause",
        "aiKeys",
        "aiModels",
        "aiPrices",
        "billingSettings",
    ];

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task ReadChangeLog_ChangeInEveryArea_ReturnsEachWithItsDetailsNewestFirst()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        var affected = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var newAdmin = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await ChangeEveryAreaOnceAsync(api, admin, affected, newAdmin);

        using var response = await admin.GetChangeLogAsync();

        string[] entries =
        [
            $$"""{"area":"minimumAppVersion","platform":"ios","oldVersion":null,"newVersion":"1.4.0",{{DescribeCommon(9, "version reason")}}}""",
            $$"""{"area":"creditCorrections","amount":5,{{DescribeCommon(8, "correction reason", affected)}}}""",
            $$"""{"area":"accountLock","isLocked":true,{{DescribeCommon(7, "account lock reason", affected)}}}""",
            $$"""{"area":"aiLock","isLocked":true,{{DescribeCommon(6, "ai lock reason", affected)}}}""",
            $$"""{"area":"adminRole","isGranted":true,{{DescribeCommon(5, reason: null, newAdmin)}}}""",
            $$"""{"area":"aiPause","isPaused":true,{{DescribeCommon(4, "pause reason")}}}""",
            $$"""{"area":"aiKeys","provider":"anthropic","name":"Third","lastCharacters":"0001","oldPosition":null,"newPosition":3,{{DescribeCommon(3)}}}""",
            $$"""{"area":"aiModels","actionKind":"refineShoppingListItem","oldModel":{"provider":"anthropic","model":"test-model"},"newModel":{"provider":"anthropic","model":"new-model"},{{DescribeCommon(2)}}}""",
            $$"""{"area":"aiPrices","model":"priced-model","oldState":null,"newState":{"validFrom":"2026-01-01","inputPerMillionTokens":1.500000,"outputPerMillionTokens":2.250000},{{DescribeCommon(1)}}}""",
            $$"""{"area":"billingSettings","settingName":"RenewalTolerance","valueKind":"duration","oldValue":"{{OldTolerance}}","newValue":"00:42:00",{{DescribeCommon(0)}}}""",
        ];
        Assert.Equal(
            $$"""{"entries":[{{string.Join(',', entries)}}],"nextCursor":null}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );

        string DescribeCommon(int milliseconds, string? reason = null, SyncTestDevice? account = null) =>
            JsonSerializer.Serialize(
                new
                {
                    changedAt = Start.AddMilliseconds(milliseconds).ToUnixTimeMilliseconds(),
                    changedBy = admin.DisplayName,
                    reason,
                    account = account is null ? null : new { accountId = account.AccountId, displayName = account.DisplayName },
                }
            )[1..^1];
    }

    [Fact]
    public async Task ReadChangeLog_EveryProtocolHasAChange_MissesNoProtocol()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        await ChangeEveryAreaOnceAsync(
            api,
            admin,
            await SyncTestDevice.SignInAsync(api, firstSync: false),
            await SyncTestDevice.SignInAsync(api, firstSync: false)
        );
        var protocols = await api.QueryDatabaseAsync(context =>
            Task.FromResult(
                context
                    .Model.GetEntityTypes()
                    .Where(type =>
                        type.ClrType == typeof(CreditCorrection) || type.GetTableName()?.EndsWith("_changes", StringComparison.Ordinal) is true
                    )
                    .Select(type => type.GetSchemaQualifiedTableName()!)
                    .ToList()
            )
        );

        var log = await admin.ReadChangeLogAsync();

        var changes = 0L;
        foreach (var protocol in protocols)
        {
            var rows = await Administration.CountRowsAsync(protocol);
            Assert.True(rows > 0, $"The test changes nothing that {protocol} records");
            changes += rows;
        }

        Assert.Equal(changes, log.Entries.Count);
    }

    [Fact]
    public async Task ReadChangeLog_Area_ReturnsOnlyItsEntries()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        await ChangeEveryAreaOnceAsync(
            api,
            admin,
            await SyncTestDevice.SignInAsync(api, firstSync: false),
            await SyncTestDevice.SignInAsync(api, firstSync: false)
        );
        var all = await admin.ReadChangeLogAsync();

        var filtered = new List<AdminChangeLogEntryResponse>();
        foreach (var area in AreasOfTheNewestChangeFirst)
        {
            filtered.Add(Assert.Single((await admin.ReadChangeLogAsync(area)).Entries));
        }

        Assert.Equal(all.Entries, filtered);
    }

    [Fact]
    public async Task ReadChangeLog_ChangingAccount_ReturnsOnlyItsEntriesAlsoWithinAnArea()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        var otherAdmin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        var affected = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await otherAdmin.ChangeAiPauseAsync(isPaused: true, "other pause").SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        await otherAdmin.ChangeAiLockAsync(affected.AccountId, isLocked: true, "other lock").SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        await admin.ChangeAiPauseAsync(isPaused: false, "own pause").SucceedAsync();

        Assert.Equal(["other lock", "other pause"], await ReadReasonsAsync(area: null, otherAdmin.AccountId));
        Assert.Equal(["other pause"], await ReadReasonsAsync("aiPause", otherAdmin.AccountId));
        Assert.Equal(["own pause"], await ReadReasonsAsync("aiPause", admin.AccountId));
        Assert.Empty(await ReadReasonsAsync("aiLock", admin.AccountId));
        Assert.Empty(await ReadReasonsAsync(area: null, affected.AccountId));

        async Task<IEnumerable<string?>> ReadReasonsAsync(string? area, Guid accountId) =>
            (await admin.ReadChangeLogAsync(area, accountId)).Entries.Select(entry => entry.Reason);
    }

    [Theory]
    [InlineData(0)]
    [InlineData(TimeSpan.TicksPerMicrosecond)]
    [InlineData(TimeSpan.TicksPerMillisecond)]
    public async Task ReadChangeLog_SeveralPages_ReturnsEachEntryOnceNewestFirst(long ticksBetweenChanges)
    {
        const int rounds = 35;
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        var affected = await SyncTestDevice.SignInAsync(api, firstSync: false);
        for (var round = 0; round < rounds; round++)
        {
            await admin.ChangeAiPauseAsync(isPaused: round % 2 == 0, $"pause {round}").SucceedAsync();
            api.TimeProvider.Advance(TimeSpan.FromTicks(ticksBetweenChanges));
            await admin.ChangeAiLockAsync(affected.AccountId, isLocked: round % 2 == 0, $"lock {round}").SucceedAsync();
            api.TimeProvider.Advance(TimeSpan.FromTicks(ticksBetweenChanges));
            await admin.CorrectCreditsAsync(affected.AccountId, 1, $"correction {round}").SucceedAsync();
            api.TimeProvider.Advance(TimeSpan.FromTicks(ticksBetweenChanges));
        }

        var first = await admin.ReadChangeLogAsync();
        var second = await admin.ReadChangeLogAsync(cursor: first.NextCursor);
        var third = await admin.ReadChangeLogAsync(cursor: second.NextCursor);

        Assert.Equal((50, 50, 5), (first.Entries.Count, second.Entries.Count, third.Entries.Count));
        Assert.Null(third.NextCursor);
        AdminChangeLogEntryResponse[] entries = [.. first.Entries, .. second.Entries, .. third.Entries];
        Assert.Equal(
            Enumerable.Range(0, rounds).SelectMany(round => new[] { $"pause {round}", $"lock {round}", $"correction {round}" }).Order(),
            entries.Select(entry => entry.Reason).Order()
        );
        Assert.Equal(entries.Select(entry => entry.ChangedAt).OrderDescending(), entries.Select(entry => entry.ChangedAt));
    }

    [Fact]
    public async Task ReadChangeLog_AccountDeleted_KeepsWhatItChangedWithoutNameAndDropsWhatConcernedIt()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        var formerAdmin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        var affected = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await formerAdmin.ChangeAiPauseAsync(isPaused: true, "pause").SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        await formerAdmin.CorrectCreditsAsync(admin.AccountId, 5, "correction").SucceedAsync();
        await formerAdmin.CorrectCreditsAsync(affected.AccountId, 5, "correction of a deleted account").SucceedAsync();
        await admin.ChangeAccountLockAsync(affected.AccountId, isLocked: true, "lock of a deleted account").SucceedAsync();

        await AdminAccountSteps.EndAccountAsync(api, formerAdmin, "deleted");
        await AdminAccountSteps.EndAccountAsync(api, affected, "deleted");

        Assert.Equal(
            [("correction", null), ("pause", null)],
            (await admin.ReadChangeLogAsync()).Entries.Select(entry => (entry.Reason, entry.ChangedBy))
        );
    }

    [Fact]
    public async Task ReadChangeLog_DeletionHasOnlyBegun_KeepsBothNames()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        var leavingAdmin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        var affected = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await leavingAdmin.ChangeAiLockAsync(affected.AccountId, isLocked: true).SucceedAsync();
        await AdminAccountSteps.EndAccountAsync(api, leavingAdmin, "beingDeleted");
        await AdminAccountSteps.EndAccountAsync(api, affected, "beingDeleted");

        var entry = Assert.Single((await admin.ReadChangeLogAsync()).Entries);

        Assert.Equal(leavingAdmin.DisplayName, entry.ChangedBy);
        Assert.Equal(new AdminAccountNameResponse(affected.AccountId, affected.DisplayName), entry.Account);
    }

    [Theory]
    [InlineData("SubscriptionQuota.prodtest", "integer")]
    [InlineData("SubscriptionQuota.formerProduct", null)]
    [InlineData("FormerSetting", null)]
    public async Task ReadChangeLog_SettingWithOrWithoutDefault_ReturnsItsKindOnlyWithDefault(string settingName, string? valueKind)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        await api.QueryDatabaseAsync(context =>
        {
            context.Add(
                new BillingSettingChange
                {
                    Id = Guid.NewGuid(),
                    SettingName = settingName,
                    ChangedAt = Start,
                    OldValue = "old",
                    NewValue = "new",
                }
            );
            return context.SaveChangesAsync(TestContext.Current.CancellationToken);
        });

        var log = await admin.ReadChangeLogAsync();

        Assert.Equal(
            new BillingSettingLogEntryResponse(settingName, valueKind, "old", "new") { ChangedAt = Start.ToUnixTimeMilliseconds() },
            Assert.Single(log.Entries)
        );
    }

    [Theory]
    [InlineData(null)]
    [InlineData("null")]
    [InlineData("""{"area":""}""")]
    [InlineData("""{"area":"unknown"}""")]
    [InlineData("""{"cursor":""}""")]
    [InlineData("""{"cursor":"no cursor"}""")]
    [InlineData("""{"cursor":"__________8AAAAAAAAAAAAAAAAAAAAA"}""")]
    [InlineData("""{"cursor":"f_________8AAAAAAAAAAAAAAAAAAAAA"}""")]
    public async Task ReadChangeLog_AreaUnknownOrCursorUnreadable_ReturnsInvalidRequest(string? body)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);

        await admin.PostJsonAsync(AdminChangeLogSteps.LogPath, body).FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    [Fact]
    public async Task ListAuthors_SeveralChangesAndDeletions_ReturnsEachRemainingAccountOnceByDisplayName()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        await admin.SetDisplayNameAsync("Berta").SucceedAsync();
        var otherAdmin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        await otherAdmin.SetDisplayNameAsync("Anna").SucceedAsync();
        var formerAdmin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        var leavingAdmin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        var affected = await SyncTestDevice.SignInAsync(api, firstSync: false);
        await admin.ChangeAiPauseAsync(isPaused: true).SucceedAsync();
        await admin.ChangeAiPauseAsync(isPaused: false).SucceedAsync();
        await admin.CorrectCreditsAsync(affected.AccountId, 5).SucceedAsync();
        await otherAdmin.ChangeAiLockAsync(affected.AccountId, isLocked: true).SucceedAsync();
        await formerAdmin.ChangeMinimumVersionAsync("1.4.0", expectedMinimumVersion: null).SucceedAsync();
        await leavingAdmin.ChangeMinimumVersionAsync("1.5.0", "1.4.0").SucceedAsync();
        await AdminAccountSteps.EndAccountAsync(api, formerAdmin, "deleted");
        await AdminAccountSteps.EndAccountAsync(api, leavingAdmin, "beingDeleted");

        var authors = await admin.ReadChangeLogAuthorsAsync();

        Assert.Equal([new AdminAccountNameResponse(otherAdmin.AccountId, "Anna"), new AdminAccountNameResponse(admin.AccountId, "Berta")], authors);
    }

    private static async Task ChangeEveryAreaOnceAsync(ApiHost api, SyncTestDevice admin, SyncTestDevice affected, SyncTestDevice newAdmin)
    {
        api.AiProvider.AcceptKeys();
        api.AiProvider.AnswerWithText(
            ItemRefinementSteps.CreateArticles(("Bananen", 3, "piece", "fruits"), ("Mehl", 500, "gram", "bakingAndCooking"))
        );
        var keyIds = await admin.ReadKeyIdsAsync();
        Func<Task<HttpResponseMessage>>[] changes =
        [
            () => admin.ChangeSettingAsync("RenewalTolerance", "00:42:00", OldTolerance),
            () => admin.PostPriceAsync("priced-model", new AiModelPriceState(new DateOnly(2026, 1, 1), 1.5m, 2.25m)),
            () => admin.ChangeModelAsync("new-model", ApiHost.AiProviderModel),
            () => admin.PostKeyAsync("Third", "test-api-key-added-0001", keyIds),
            () => admin.ChangeAiPauseAsync(isPaused: true, "pause reason"),
            () => admin.ChangeAdminRoleAsync(newAdmin.AccountId, isGranted: true),
            () => admin.ChangeAiLockAsync(affected.AccountId, isLocked: true, "ai lock reason"),
            () => admin.ChangeAccountLockAsync(affected.AccountId, isLocked: true, "account lock reason"),
            () => admin.CorrectCreditsAsync(affected.AccountId, 5, "correction reason"),
            () => admin.ChangeMinimumVersionAsync("1.4.0", expectedMinimumVersion: null, reason: "version reason"),
        ];
        foreach (var change in changes)
        {
            await change().SucceedAsync();
            api.TimeProvider.Advance(TimeSpan.FromMilliseconds(1));
        }
    }
}
