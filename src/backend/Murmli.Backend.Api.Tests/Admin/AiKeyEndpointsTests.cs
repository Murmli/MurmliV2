using System.Diagnostics;
using System.Net;
using System.Net.Http.Json;
using System.Text;
using Microsoft.AspNetCore.DataProtection;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Data.Ai;
using Npgsql;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Admin;

public class AiKeyEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string NewKey = "test-api-key-added-0001";

    private const string OtherNewKey = "test-api-key-added-0002";

    private static readonly string[] StartKeys = ApiHost.AiProviderApiKeys.Split(',');

    private static readonly Dictionary<string, string?> WithoutStartKeys = new() { ["Anthropic:ApiKeys"] = "none" };

    private static readonly Dictionary<string, string?> FastRetries = new() { ["Database:MaxRetryDelay"] = "00:00:00.010" };

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    [Fact]
    public async Task AddKey_Accepted_IsUsedAfterTheStatedTimeAlsoOnAnotherHost()
    {
        await using var api = await ApiHost.StartAsync(connectionString, WithoutStartKeys);
        await using var otherApi = await ApiHost.StartAsync(connectionString, WithoutStartKeys);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AcceptKeys();

        using var response = await admin.PostKeyAsync("  Erster ", NewKey, []);

        var added = await AdminSettingSteps.ReadAsync<AiKeyResponse>(response);
        Assert.Equal(new AiKeyResponse(added.Id, "anthropic", "Erster", "0001", IsReadable: true), added);
        var test = Assert.Single(api.AiProvider.Requests);
        Assert.Equal((NewKey, HttpMethod.Get, "/v1/models"), (test.ApiKey, test.Method, test.Path));
        var list = await admin.ReadKeysAsync();
        Assert.Equal([added], list.Keys);
        Assert.Equal(
            [
                new AiKeyChangeResponse(
                    "anthropic",
                    "Erster",
                    "0001",
                    OldPosition: null,
                    NewPosition: 1,
                    api.TimeProvider.GetUtcNow().ToUnixTimeMilliseconds(),
                    admin.DisplayName
                ),
            ],
            list.Changes
        );
        Assert.Equal([NewKey], await RefineAfterAsync(api, list.AppliesWithinSeconds));
        Assert.Equal([NewKey], await RefineAfterAsync(otherApi, list.AppliesWithinSeconds));
    }

    [Fact]
    public async Task RemoveKey_Stored_IsNoLongerUsedAfterTheStatedTime()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();

        using var response = await admin.RemoveKeyAsync(keyIds[0], keyIds);

        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        var list = await admin.ReadKeysAsync();
        Assert.Equal([keyIds[1]], list.Keys.Select(key => key.Id));
        Assert.Equal((1, null), GetPositions(Assert.Single(list.Changes)));
        Assert.Equal([1], await ReadPositionsAsync(api));
        Assert.Equal([StartKeys[1]], await RefineAfterAsync(api, list.AppliesWithinSeconds));
    }

    [Fact]
    public async Task RemoveKey_WhileAnotherHostReadsTheKeys_IsNoLongerUsedThereAfterTheStatedTime()
    {
        var read = new InterruptedRead("ai.provider_keys");
        await using var api = await ApiHost.StartAsync(connectionString);
        await using var readingApi = await ApiHost.StartAsync(connectionString, interceptor: read);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        var readingTime = TimeSpan.FromSeconds(70);
        read.Interruption = async () =>
        {
            using var removal = await admin.RemoveKeyAsync(keyIds[0], keyIds);
            Assert.Equal(HttpStatusCode.NoContent, removal.StatusCode);
            readingApi.TimeProvider.Advance(readingTime);
        };
        read.StatementsUntilInterruption = 1;
        var keysOfTheInterruptedRead = await RefineAfterAsync(readingApi, 60);

        var remainingSeconds = (await admin.ReadKeysAsync()).AppliesWithinSeconds - (int)readingTime.TotalSeconds;

        Assert.Equal([StartKeys[0]], keysOfTheInterruptedRead);
        Assert.Equal([StartKeys[1]], await RefineAfterAsync(readingApi, remainingSeconds));
    }

    // The provider skips a refused key for a minute, which must not hit the key that takes its position
    [Fact]
    public async Task RemoveKey_RefusedJustBefore_LeavesTheNextKeyUsable()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        Assert.Equal(StartKeys, await RefineAfterAsync(api, 30, lastKey: StartKeys[1]));

        using var response = await admin.RemoveKeyAsync(keyIds[0], keyIds);

        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        Assert.Equal([StartKeys[1]], await RefineAfterAsync(api, 30));
    }

    [Fact]
    public async Task MoveKey_ToFirstPosition_IsAskedFirst()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Anthropic:ApiKeys"] = "test-key-a,test-key-b,test-key-c" }
        );
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();

        using var response = await admin.MoveKeyAsync(keyIds[2], 1, keyIds);

        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        var list = await admin.ReadKeysAsync();
        Assert.Equal([keyIds[2], keyIds[0], keyIds[1]], list.Keys.Select(key => key.Id));
        Assert.Equal((3, 1), GetPositions(Assert.Single(list.Changes)));
        Assert.Equal([1, 2, 3], await ReadPositionsAsync(api));
        Assert.Equal(["test-key-c", "test-key-a", "test-key-b"], await RefineAfterAsync(api, list.AppliesWithinSeconds, lastKey: "test-key-b"));
    }

    [Fact]
    public async Task MoveKey_SamePosition_WritesNothing()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();

        using var response = await admin.MoveKeyAsync(keyIds[1], 2, keyIds);

        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        await AssertUnchangedAsync(api, admin, keyIds);
    }

    [Theory]
    [InlineData("refused", "invalid")]
    [InlineData("paymentRequired", "exhausted")]
    [InlineData("spendLimitReached", "exhausted")]
    [InlineData("creditBalanceTooLow", "exhausted")]
    [InlineData("accessDenied", "forbidden")]
    [InlineData("badRequest", "other")]
    [InlineData("notFound", "other")]
    [InlineData("requestTimeout", null)]
    [InlineData("rateLimited", null)]
    [InlineData("overloaded", null)]
    [InlineData("connectionLost", null)]
    [InlineData("unreadableBody", null)]
    [InlineData("unexpectedException", null)]
    public async Task AddKey_TestNotPassed_StoresNothingAndLogsNoKey(string refusal, string? expectedReason)
    {
        const string message = $"The provider failed on purpose with the key {NewKey}.";
        var activities = new List<Activity>();
        var logRecords = new List<LogRecord>();
        string answer;
        await using (var api = await ApiHost.StartAsync(connectionString, activities: activities, logRecords: logRecords))
        {
            var admin = await SignInAdminAsync(api);
            var keyIds = await admin.ReadKeyIdsAsync();
            api.AiProvider.KeyTestAnswer = (_, _) => Task.FromResult(CreateRefusal());

            using var response = await admin.PostKeyAsync("Dritter", NewKey, keyIds);

            if (expectedReason is null)
            {
                await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadGateway, TestProblemTypes.AiProviderUnavailable);
            }
            else
            {
                var problem = await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.AiKeyNotAccepted);
                Assert.Equal(expectedReason, problem.GetProperty("reason").GetString());
            }

            answer = await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken);
            Assert.Single(api.AiProvider.Requests);
            await AssertUnchangedAsync(api, admin, keyIds);
        }

        Assert.DoesNotContain(NewKey, answer, StringComparison.Ordinal);
        Assert.All(activities, activity => Assert.DoesNotContain(NewKey, TestTelemetry.Describe(activity), StringComparison.Ordinal));
        Assert.All(logRecords, logRecord => Assert.DoesNotContain(NewKey, TestTelemetry.Describe(logRecord), StringComparison.Ordinal));
        Assert.Contains(logRecords, logRecord => logRecord.EventId.Name == (expectedReason is null ? "AiCallFailed" : "AiCallRejected"));

        HttpResponseMessage CreateRefusal() =>
            refusal switch
            {
                "refused" => AiProviderHttpMessageHandler.CreateError(401, "authentication_error", message),
                "paymentRequired" => AiProviderHttpMessageHandler.CreateError(402, "billing_error", message),
                "spendLimitReached" => AiProviderHttpMessageHandler.CreateError(429, "rate_limit_error", message, "enforced_spend_limit_reached"),
                "creditBalanceTooLow" => AiProviderHttpMessageHandler.CreateError(400, "invalid_request_error", $"Your credit balance is too low. {message}"),
                "accessDenied" => AiProviderHttpMessageHandler.CreateError(403, "permission_error", message),
                "badRequest" => AiProviderHttpMessageHandler.CreateError(400, "invalid_request_error", message),
                "notFound" => AiProviderHttpMessageHandler.CreateError(404, "not_found_error", message),
                "requestTimeout" => AiProviderHttpMessageHandler.CreateError(408, "timeout_error", message),
                "rateLimited" => AiProviderHttpMessageHandler.CreateError(429, "rate_limit_error", message),
                "overloaded" => AiProviderHttpMessageHandler.CreateError(529, "overloaded_error", message),
                // Without the key: HttpClient logs this exception itself, and its message never comes from the provider
                "connectionLost" => throw new HttpRequestException("The connection failed on purpose."),
                "unreadableBody" => new HttpResponseMessage { Content = new StringContent(message) },
                "unexpectedException" => throw new InvalidOperationException(message),
                _ => throw new ArgumentOutOfRangeException(nameof(refusal), refusal, null),
            };
    }

    [Fact]
    public async Task AddKey_ProviderSilentForFifteenSeconds_ReturnsProviderUnavailable()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        var test = api.AiProvider.HoldKeyTest();
        var addition = admin.PostKeyAsync("Dritter", NewKey, keyIds);
        await test.WaitForCallAsync();

        api.TimeProvider.Advance(TimeSpan.FromSeconds(15));

        using var response = await addition.WaitAsync(TimeSpan.FromSeconds(10), TestContext.Current.CancellationToken);
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadGateway, TestProblemTypes.AiProviderUnavailable);
        await AssertUnchangedAsync(api, admin, keyIds);
    }

    [Fact]
    public async Task AddKey_RequestAbortedDuringTheTest_StoresNothingAndLogsNoFailedCall()
    {
        var logRecords = new List<LogRecord>();
        await using (var api = await ApiHost.StartAsync(connectionString, logRecords: logRecords))
        {
            var admin = await SignInAdminAsync(api);
            var test = api.AiProvider.HoldKeyTest();
            using var abortion = CancellationTokenSource.CreateLinkedTokenSource(TestContext.Current.CancellationToken);
            using var request = new HttpRequestMessage(HttpMethod.Post, "/v1/admin/ai/keys");
            request.Headers.Authorization = new("Bearer", TestTokens.Create(admin.AuthUserId));
            request.Content = JsonContent.Create(
                new
                {
                    provider = "anthropic",
                    name = "Dritter",
                    key = NewKey,
                    expectedKeyIds = await admin.ReadKeyIdsAsync(),
                }
            );
            var addition = api.HttpClient.SendAsync(request, abortion.Token);
            await test.WaitForCallAsync();

            await abortion.CancelAsync();
            await Assert.ThrowsAnyAsync<OperationCanceledException>(() => addition);
            await test.WaitForCancellationAsync();
        }

        Assert.DoesNotContain(logRecords, logRecord => logRecord.EventId.Name == "AiCallFailed");
        await using var laterApi = await ApiHost.StartAsync(connectionString);
        Assert.Equal(StartKeys.Length, (await ReadPositionsAsync(laterApi)).Count);
    }

    [Theory]
    [InlineData("Erster " + NewKey)]
    [InlineData("TEST-API-KEY-ADDED-0001")]
    [InlineData("sk-ant-")]
    [InlineData("Erster SK-ANT-")]
    public async Task AddKey_NameContainsKey_IsRefusedWithoutCallingTheProvider(string name) =>
        await AssertAdditionInvalidAsync(new { provider = "anthropic", name, key = NewKey, expectedKeyIds = Array.Empty<Guid>() });

    [Theory]
    [InlineData(null, "Erster", NewKey)]
    [InlineData("openai", "Erster", NewKey)]
    [InlineData("Anthropic", "Erster", NewKey)]
    [InlineData("anthropic", null, NewKey)]
    [InlineData("anthropic", "  ", NewKey)]
    [InlineData("anthropic", "a\0b", NewKey)]
    [InlineData("anthropic", "Erster", null)]
    [InlineData("anthropic", "Erster", "")]
    [InlineData("anthropic", "Erster", "test-api-key,added-0001")]
    [InlineData("anthropic", "Erster", "test-api-key added-0001")]
    [InlineData("anthropic", "Erster", "test-api-key-added-0001 ")]
    [InlineData("anthropic", "Erster", "test-api-key-added-000ä")]
    [InlineData("anthropic", "Erster", "test-api-key-added-0001\"")]
    public async Task AddKey_FieldMissingOrNotAllowed_IsRefusedWithoutCallingTheProvider(string? provider, string? name, string? key) =>
        await AssertAdditionInvalidAsync(new { provider, name, key, expectedKeyIds = Array.Empty<Guid>() });

    [Theory]
    [InlineData(101, 20, true)]
    [InlineData(1, 19, true)]
    [InlineData(1, 501, true)]
    [InlineData(1, 20, false)]
    public async Task AddKey_LengthOutOfRangeOrWithoutExpectedKeys_IsRefusedWithoutCallingTheProvider(int nameLength, int keyLength, bool hasExpectedKeyIds) =>
        await AssertAdditionInvalidAsync(
            new
            {
                provider = "anthropic",
                name = new string('n', nameLength),
                key = new string('k', keyLength),
                expectedKeyIds = hasExpectedKeyIds ? Array.Empty<Guid>() : null,
            }
        );

    [Theory]
    [InlineData(1, 20)]
    [InlineData(100, 500)]
    public async Task AddKey_OutermostLengths_AreStored(int nameLength, int keyLength)
    {
        await using var api = await ApiHost.StartAsync(connectionString, WithoutStartKeys);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AcceptKeys();
        var name = new string('n', nameLength);

        using var response = await admin.PostKeyAsync(name, new string('k', keyLength), []);

        var added = await AdminSettingSteps.ReadAsync<AiKeyResponse>(response);
        Assert.Equal((name, "kkkk"), (added.Name, added.LastCharacters));
    }

    [Theory]
    [InlineData("PUT", null)]
    [InlineData("PUT", "{}")]
    [InlineData("PUT", """{"position":1}""")]
    [InlineData("PUT", """{"expectedKeyIds":["b3e8e0a4-6a53-4f0e-9f0c-3f6d3e0c7a11"]}""")]
    [InlineData("PUT", """{"position":0,"expectedKeyIds":["b3e8e0a4-6a53-4f0e-9f0c-3f6d3e0c7a11"]}""")]
    [InlineData("PUT", """{"position":2,"expectedKeyIds":["b3e8e0a4-6a53-4f0e-9f0c-3f6d3e0c7a11"]}""")]
    [InlineData("DELETE", null)]
    [InlineData("DELETE", "{}")]
    public async Task ChangeKey_FieldMissingOrNotAllowed_ReturnsInvalidRequest(string method, string? body)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();

        using var response = await admin.SendKeyAsync(
            new HttpMethod(method),
            body is null ? null : new StringContent(body, Encoding.UTF8, "application/json"),
            method == "PUT" ? $"/{keyIds[0]}/position" : $"/{keyIds[0]}"
        );

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        await AssertUnchangedAsync(api, admin, keyIds);
    }

    [Theory]
    [InlineData("POST", "otherOrder")]
    [InlineData("POST", "missingKey")]
    [InlineData("PUT", "otherOrder")]
    [InlineData("PUT", "missingKey")]
    [InlineData("PUT", "unknownKey")]
    [InlineData("DELETE", "otherOrder")]
    [InlineData("DELETE", "missingKey")]
    [InlineData("DELETE", "unknownKey")]
    public async Task ChangeKeys_OtherListThanExpected_ReturnsConflictWithoutCallingTheProvider(string method, string difference)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        Guid[] expectedKeyIds = difference switch
        {
            "otherOrder" => [keyIds[1], keyIds[0]],
            "missingKey" => [keyIds[0]],
            _ => keyIds,
        };

        using var response = await ChangeAsync(admin, method, difference == "unknownKey" ? Guid.NewGuid() : keyIds[0], expectedKeyIds);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Conflict, TestProblemTypes.AiKeysChanged);
        Assert.Empty(api.AiProvider.Requests);
        await AssertUnchangedAsync(api, admin, keyIds);
    }

    [Fact]
    public async Task AddKey_ListChangedDuringTheTest_ReturnsConflict()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        var test = api.AiProvider.HoldKeyTest();
        var addition = admin.PostKeyAsync("Dritter", NewKey, keyIds);
        await test.WaitForCallAsync();
        using var removal = await admin.RemoveKeyAsync(keyIds[1], keyIds);

        test.Release(AiProviderHttpMessageHandler.CreateModelList());

        using var response = await addition;
        Assert.Equal(HttpStatusCode.NoContent, removal.StatusCode);
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Conflict, TestProblemTypes.AiKeysChanged);
        await AssertOnlyRemovalStoredAsync(admin, [keyIds[0]]);
    }

    [Fact]
    public async Task AddKey_ListChangedBetweenReadingListAndKeys_ReturnsConflict()
    {
        var read = new InterruptedRead("ai.provider_key");
        await using var api = await ApiHost.StartAsync(connectionString, interceptor: read);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        api.AiProvider.AcceptKeys();
        read.Interruption = async () =>
        {
            using var removal = await admin.RemoveKeyAsync(keyIds[1], keyIds);
            Assert.Equal(HttpStatusCode.NoContent, removal.StatusCode);
        };
        read.StatementsUntilInterruption = 1;

        using var response = await admin.PostKeyAsync("Dritter", NewKey, keyIds);

        Assert.Equal(0, read.StatementsUntilInterruption);
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Conflict, TestProblemTypes.AiKeysChanged);
        await AssertOnlyRemovalStoredAsync(admin, [keyIds[0]]);
    }

    // An addition and a removal touch no common key, so only the version of the list tells them apart
    [Fact]
    public async Task ChangeKeys_TwoAtTheSameTime_StoresOne()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        api.AiProvider.AcceptKeys();
        Task<HttpResponseMessage>[] changes;
        await using (await Administration.LockAiKeyListsAsync())
        {
            changes = [admin.PostKeyAsync("Dritter", NewKey, keyIds), admin.RemoveKeyAsync(keyIds[1], keyIds)];
            await Administration.WaitForLockWaitersAsync(changes.Length);
        }

        await AssertOneStoredAsync(api, admin, changes);
    }

    [Fact]
    public async Task AddKey_TwoFirstKeysAtTheSameTime_StoresOne()
    {
        await using var api = await ApiHost.StartAsync(connectionString, WithoutStartKeys);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AcceptKeys();
        Task<HttpResponseMessage>[] changes;
        await using (await Administration.BeginAiKeyListInsertAsync("anthropic"))
        {
            changes = [admin.PostKeyAsync("Erster", NewKey, []), admin.PostKeyAsync("Erster", OtherNewKey, [])];
            await Administration.WaitForLockWaitersAsync(changes.Length);
        }

        await AssertOneStoredAsync(api, admin, changes);
    }

    [Theory]
    [InlineData("POST", true)]
    [InlineData("POST", false)]
    [InlineData("PUT", true)]
    [InlineData("PUT", false)]
    [InlineData("DELETE", true)]
    [InlineData("DELETE", false)]
    public async Task ChangeKeys_AnswerOfTheCommitLost_CountsAsStored(string method, bool reachesDatabase)
    {
        var commits = new LostCommitAnswer { ReachesDatabase = reachesDatabase };
        await using var api = await ApiHost.StartAsync(connectionString, FastRetries, interceptor: commits);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        api.AiProvider.AcceptKeys();
        commits.CommitsUntilLoss = 1;

        using var response = await ChangeAsync(admin, method, keyIds[1], keyIds);

        Assert.True(response.IsSuccessStatusCode);
        Assert.Equal(0, commits.CommitsUntilLoss);
        var list = await admin.ReadKeysAsync();
        Assert.Single(list.Changes);
        Assert.Equal(
            method switch
            {
                "POST" => ["Startwert 1", "Startwert 2", "Neuer"],
                "PUT" => ["Startwert 2", "Startwert 1"],
                _ => ["Startwert 1"],
            },
            list.Keys.Select(key => key.Name)
        );
    }

    [Theory]
    [InlineData("POST")]
    [InlineData("PUT")]
    [InlineData("DELETE")]
    public async Task ChangeKeys_OneOfTheWritesFails_ChangesNothing(string method)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        api.AiProvider.AcceptKeys();
        await Administration.FailWritesAsync("ai.provider_keys", "INSERT OR UPDATE OR DELETE", "true", PostgresErrorCodes.RaiseException);

        using var response = await ChangeAsync(admin, method, keyIds[1], keyIds);

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        await AssertUnchangedAsync(api, admin, keyIds);
    }

    [Fact]
    public async Task RemoveKey_ListLocked_ReturnsServiceUnavailableInTime()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?>(FastRetries) { ["Sync:LockTimeout"] = "00:00:00.100" }
        );
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        await using (await Administration.LockAiKeyListsAsync())
        {
            // Less than a single attempt with the default command timeout of 30 s
            using var response = await admin
                .RemoveKeyAsync(keyIds[0], keyIds)
                .WaitAsync(TimeSpan.FromSeconds(20), TestContext.Current.CancellationToken);

            await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        }

        await AssertUnchangedAsync(api, admin, keyIds);
    }

    [Fact]
    public async Task ChangeKeys_AccountDeletedMeanwhile_ReturnsAccountGone()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        api.AiProvider.AcceptKeys();
        await using var deletion = await Administration.BeginUserDeletionAsync(formerAdmin.AccountId);
        var addition = formerAdmin.PostKeyAsync("Dritter", NewKey, keyIds);
        await Administration.WaitForLockWaitersAsync(1);

        await deletion.CommitAsync();

        using var response = await addition;
        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await AssertUnchangedAsync(api, admin, keyIds);
    }

    [Fact]
    public async Task GetKeys_AccountDeleted_KeepsItsChangesWithoutName()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var formerAdmin = await SignInAdminAsync(api);
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        using var firstRemoval = await formerAdmin.RemoveKeyAsync(keyIds[0], keyIds);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        using var secondRemoval = await admin.RemoveKeyAsync(keyIds[1], [keyIds[1]]);

        Assert.Equal(HttpStatusCode.NoContent, await api.DeleteMeAsync(formerAdmin.AuthUserId));

        var changes = (await admin.ReadKeysAsync()).Changes;
        Assert.Equal(
            [("Startwert 2", admin.DisplayName), ("Startwert 1", null)],
            changes.Select(change => (change.Name, change.ChangedBy))
        );
    }

    [Fact]
    public async Task GetKeys_KeyUnreadable_MarksItAndLeavesItRemovable()
    {
        await using (await ApiHost.StartAsync(connectionString)) { }

        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["DataProtection:Certificate"] = TestCertificates.CreateWithRsaKey() }
        );
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AcceptKeys();
        var keyIds = await admin.ReadKeyIdsAsync();
        using var addition = await admin.PostKeyAsync("Dritter", NewKey, keyIds);
        var added = await AdminSettingSteps.ReadAsync<AiKeyResponse>(addition);

        var listed = (await admin.ReadKeysAsync()).Keys;

        Assert.Equal([false, false, true], listed.Select(key => key.IsReadable));
        using var removal = await admin.RemoveKeyAsync(keyIds[0], [.. keyIds, added.Id]);
        Assert.Equal(HttpStatusCode.NoContent, removal.StatusCode);
        Assert.Equal([keyIds[1], added.Id], await admin.ReadKeyIdsAsync());
    }

    [Theory]
    [InlineData("GET")]
    [InlineData("POST")]
    public async Task Keys_KeyRingDisturbed_ReturnServiceUnavailable(string method)
    {
        var dataProtection = new DisturbedDataProtectionProvider();
        await using var api = await ApiHost.StartAsync(
            connectionString,
            configureServices: services => services.AddSingleton<IDataProtectionProvider>(dataProtection)
        );
        var admin = await SignInAdminAsync(api);
        var keyIds = await admin.ReadKeyIdsAsync();
        api.AiProvider.AcceptKeys();
        dataProtection.IsDisturbed = true;

        using var response =
            method == "GET" ? await admin.SendKeyAsync(HttpMethod.Get, content: null) : await admin.PostKeyAsync("Dritter", NewKey, keyIds);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        dataProtection.IsDisturbed = false;
        await AssertUnchangedAsync(api, admin, keyIds);
    }

    private Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);

    private static Task<HttpResponseMessage> ChangeAsync(SyncTestDevice admin, string method, Guid keyId, Guid[] expectedKeyIds) =>
        method switch
        {
            "POST" => admin.PostKeyAsync("Neuer", NewKey, expectedKeyIds),
            "PUT" => admin.MoveKeyAsync(keyId, 1, expectedKeyIds),
            "DELETE" => admin.RemoveKeyAsync(keyId, expectedKeyIds),
            _ => throw new ArgumentOutOfRangeException(nameof(method), method, null),
        };

    // Returns the keys in the order in which the provider got them for one entry, all but the last refused
    private static async Task<IEnumerable<string>> RefineAfterAsync(ApiHost api, int seconds, string? lastKey = null)
    {
        api.AiProvider.Answer = (request, _) =>
            Task.FromResult(
                lastKey is null || request.ApiKey == lastKey
                    ? AiProviderHttpMessageHandler.CreateText(ItemRefinementSteps.CreateArticles(("Hafermilch", null, null, "dairy")))
                    : AiProviderHttpMessageHandler.CreateError(401, "authentication_error")
            );
        api.TimeProvider.Advance(TimeSpan.FromSeconds(seconds));
        await ItemRefinementSteps.CreateRawItemAsync(api);
        var previousCount = api.AiProvider.Requests.Count;
        await ItemRefinementSteps.RunAsync(api);
        return api.AiProvider.Requests.Skip(previousCount).Select(request => request.ApiKey);
    }

    private async Task AssertAdditionInvalidAsync(object body)
    {
        await using var api = await ApiHost.StartAsync(connectionString, WithoutStartKeys);
        var admin = await SignInAdminAsync(api);
        api.AiProvider.AcceptKeys();

        using var response = await admin.SendKeyAsync(HttpMethod.Post, JsonContent.Create(body));

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
        Assert.Empty(api.AiProvider.Requests);
        Assert.Empty((await admin.ReadKeysAsync()).Keys);
    }

    private static async Task AssertUnchangedAsync(ApiHost api, SyncTestDevice admin, Guid[] keyIds)
    {
        var list = await admin.ReadKeysAsync();
        Assert.Equal(keyIds, list.Keys.Select(key => key.Id));
        Assert.Empty(list.Changes);
        Assert.Equal(
            1,
            await api.QueryDatabaseAsync(context =>
                context.Set<AiProviderKeyList>().Select(entry => entry.Version).SingleAsync(TestContext.Current.CancellationToken)
            )
        );
    }

    private static async Task AssertOnlyRemovalStoredAsync(SyncTestDevice admin, Guid[] remainingKeyIds)
    {
        var list = await admin.ReadKeysAsync();
        Assert.Equal(remainingKeyIds, list.Keys.Select(key => key.Id));
        Assert.Null(Assert.Single(list.Changes).NewPosition);
    }

    private static async Task AssertOneStoredAsync(ApiHost api, SyncTestDevice admin, Task<HttpResponseMessage>[] changes)
    {
        using var firstResponse = await changes[0];
        using var secondResponse = await changes[1];
        var (winner, loser) = firstResponse.IsSuccessStatusCode ? (firstResponse, secondResponse) : (secondResponse, firstResponse);
        Assert.True(winner.IsSuccessStatusCode);
        await SyncTestDevice.AssertProblemAsync(loser, HttpStatusCode.Conflict, TestProblemTypes.AiKeysChanged);
        var list = await admin.ReadKeysAsync();
        Assert.Single(list.Changes);
        Assert.Equal(Enumerable.Range(1, list.Keys.Count), await ReadPositionsAsync(api));
    }

    private static Task<List<int>> ReadPositionsAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context =>
            context
                .Set<AiProviderKey>()
                .OrderBy(key => key.Position)
                .Select(key => key.Position)
                .ToListAsync(TestContext.Current.CancellationToken)
        );

    private static (int? OldPosition, int? NewPosition) GetPositions(AiKeyChangeResponse change) => (change.OldPosition, change.NewPosition);
}
