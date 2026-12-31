using System.Diagnostics;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Net.Sockets;
using System.Text;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Hosting;
using Murmli.Backend.Api.Tests.Infrastructure;
using Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Data.Accounts;
using Murmli.Backend.Data.Identity;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Protocol;

namespace Murmli.Backend.Api.Tests.Users;

public class UserEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    public static TheoryData<Exception> AuthServiceTransportFailures =>
        new()
        {
            // HttpClient reports its own timeout as a TaskCanceledException wrapping a TimeoutException
            new TaskCanceledException(
                "The request was canceled due to the configured HttpClient.Timeout of 10 seconds elapsing.",
                new TimeoutException()
            ),
            new HttpRequestException(
                HttpRequestError.ConnectionError,
                "Connection refused (auth.test:80)",
                new SocketException((int)SocketError.ConnectionRefused)
            ),
        };

    public static TheoryData<string, string> InvalidDisplayNames =>
        new()
        {
            { "", "empty" },
            { "   ", "empty" },
            { new string('a', 41), "tooLong" },
            { "a\nb", "invalidCharacters" },
            { "a\u0007", "invalidCharacters" },
            { "a\u2028b", "invalidCharacters" },
            { "\u202Eab", "invalidCharacters" },
            { "a\uFFFE", "invalidCharacters" },
        };

    [Fact]
    public async Task GetMe_WithoutToken_ReturnsUnauthorized()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        using var response = await api.HttpClient.GetAsync("/v1/users/me", TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task GetMe_TokenForOtherAudience_ReturnsUnauthorized()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        using var response = await SendGetMeAsync(api, TestTokens.Create("AuthUser0000000000000000000001", "other-audience"));

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task GetMe_FirstRequest_CreatesUser()
    {
        const string authUserId = "AuthUser0000000000000000000001";
        await using var api = await ApiHost.StartAsync(connectionString);

        var userId = await api.GetMeAsync(authUserId);

        var user = Assert.Single(await ReadUsersAsync(api));
        Assert.Equal(authUserId, user.AuthUserId);
        Assert.Equal(user.Id, userId);
    }

    [Fact]
    public async Task GetMe_NewAccount_ReturnsUnconfirmedRandomDisplayName()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        var user = await api.GetUserAsync("AuthUser0000000000000000000001");

        Assert.Matches(@"\AMurmli [1-9][0-9]{3}\z", user.DisplayName);
        Assert.False(user.DisplayNameConfirmed);
        var storedUser = Assert.Single(await ReadUsersAsync(api));
        Assert.Equal((user.DisplayName, (DateTimeOffset?)null), (storedUser.DisplayName, storedUser.DisplayNameConfirmedAt));
    }

    [Fact]
    public async Task GetMe_NewAccount_HasNoRoles()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        await api.GetMeAsync("AuthUser0000000000000000000001");

        Assert.Empty(Assert.Single(await ReadUsersAsync(api)).Roles);
    }

    [Fact]
    public async Task GetMe_LocalTestUserConfigured_GrantsAdminAccessOnlyToTestUser()
    {
        const string testUserId = "AuthUser0000000000000000000001";
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Admin:LocalTestUserId"] = testUserId },
            environmentName: Environments.Development
        );

        var testUser = await SyncTestDevice.SignInAsync(api, testUserId, firstSync: false);
        var otherUser = await SyncTestDevice.SignInAsync(api, "AuthUser0000000000000000000002", firstSync: false);

        using var testUserResponse = await testUser.SendAuthorizedAsync(HttpMethod.Get, "/v1/admin/access");
        using var otherUserResponse = await otherUser.SendAuthorizedAsync(HttpMethod.Get, "/v1/admin/access");
        Assert.Equal((HttpStatusCode.NoContent, HttpStatusCode.Forbidden), (testUserResponse.StatusCode, otherUserResponse.StatusCode));
    }

    [Theory]
    [InlineData(true, HttpStatusCode.NoContent)]
    [InlineData(false, HttpStatusCode.Forbidden)]
    [InlineData(1, HttpStatusCode.Forbidden)]
    [InlineData(null, HttpStatusCode.Forbidden)]
    public async Task GetMe_NewAccount_GrantsAdminAccessOnlyForTrueInitialAdminClaim(object? initialAdmin, HttpStatusCode expectedStatusCode)
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        var statusCode = await SignInAndRequestAdminAccessAsync(
            api,
            TestTokens.Create("AuthUser0000000000000000000001", initialAdmin: initialAdmin)
        );

        Assert.Equal(expectedStatusCode, statusCode);
    }

    [Fact]
    public async Task GetMe_InitialAdminClaimForExistingAccount_GrantsNoAdminAccess()
    {
        const string authUserId = "AuthUser0000000000000000000001";
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(authUserId);

        var statusCode = await SignInAndRequestAdminAccessAsync(api, TestTokens.Create(authUserId, initialAdmin: true));

        Assert.Equal(HttpStatusCode.Forbidden, statusCode);
    }

    [Fact]
    public async Task GetMe_InitialAdminClaimAfterRevocation_DoesNotRestoreAdminAccess()
    {
        const string authUserId = "AuthUser0000000000000000000001";
        await using var api = await ApiHost.StartAsync(connectionString);
        var token = TestTokens.Create(authUserId, initialAdmin: true);
        Assert.Equal(HttpStatusCode.NoContent, await SignInAndRequestAdminAccessAsync(api, token));
        await new DatabaseAdministration(connectionString).SetAdminAccessAsync(await api.GetMeAsync(authUserId), hasAdminAccess: false);

        var statusCode = await SignInAndRequestAdminAccessAsync(api, token);

        Assert.Equal(HttpStatusCode.Forbidden, statusCode);
    }

    [Fact]
    public async Task GetMe_InitialAdminClaimAfterDeletion_GrantsNewAccountAdminAccess()
    {
        const string authUserId = "AuthUser0000000000000000000001";
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(authUserId);
        await DeleteMeAsync(api, TestTokens.Create(authUserId));
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));

        var statusCode = await SignInAndRequestAdminAccessAsync(
            api,
            TestTokens.Create(authUserId, issuedAt: api.TimeProvider.GetUtcNow(), initialAdmin: true)
        );

        Assert.Equal(HttpStatusCode.NoContent, statusCode);
    }

    [Fact]
    public async Task GetMe_ConcurrentFirstRequests_CreateOneUser()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        var userIds = await Task.WhenAll(Enumerable.Range(0, 10).Select(_ => api.GetMeAsync("AuthUser0000000000000000000001")));

        var user = Assert.Single(await ReadUsersAsync(api));
        Assert.All(userIds, userId => Assert.Equal(user.Id, userId));
    }

    [Fact]
    public async Task GetMe_RepeatedRequest_ReturnsSameUser()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var firstUserId = await api.GetMeAsync("AuthUser0000000000000000000001");

        var secondUserId = await api.GetMeAsync("AuthUser0000000000000000000001");

        Assert.Equal(firstUserId, secondUserId);
        Assert.Single(await ReadUsersAsync(api));
    }

    [Fact]
    public async Task PutDisplayName_ValidName_ConfirmsAndSecondDeviceReceivesProfile()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SyncTestDevice.SignInAsync(api);
        var secondDevice = await SyncProfileOnSecondDeviceAsync(device);

        using var response = await device.SetDisplayNameAsync("Anna");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var expectedUser = new UserResponse(device.AccountId, "Anna", DisplayNameConfirmed: true);
        Assert.Equal(expectedUser, await response.Content.ReadFromJsonAsync<UserResponse>(TestContext.Current.CancellationToken));
        Assert.Equal(expectedUser, await api.GetUserAsync(device.AuthUserId));
        var user = await ReadUserAsync(api, device.AccountId);
        Assert.Equal(
            ((DateTimeOffset?)api.TimeProvider.GetUtcNow(), (DateOnly?)new DateOnly(2026, 1, 1), (int?)1),
            (user.DisplayNameConfirmedAt, user.DisplayNameChangedOn, user.DisplayNameChangeCount)
        );
        Assert.Equal(ConfirmedProfileJson("Anna"), await ReadProfileChangeAsync(secondDevice));
    }

    [Fact]
    public async Task PutDisplayName_BeforeFirstSync_CreatesPersonalScopeWithFirstListAndConfirmedProfile()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        using var response = await device.SetDisplayNameAsync("Anna");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var firstSync = await device.SyncAsync([SyncTestDevice.AccountProfileDataType, SyncTestDevice.ShoppingListDataType], []);
        var personalScope = Assert.Single(firstSync.Scopes, block => block.Kind == SyncScope.PersonalKind);
        Assert.Equal(ConfirmedProfileJson("Anna"), Assert.Single(personalScope.Records).Fields.GetRawText());
        Assert.Single(firstSync.Scopes, block => block.Kind == SyncTestDevice.ShoppingListScopeKind);
    }

    [Fact]
    public async Task PutDisplayName_SameUnconfirmedName_ConfirmsWithoutCountingChange()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:MaxDisplayNameChangesPerDay"] = "1" }
        );
        var device = await SyncTestDevice.SignInAsync(api);
        var secondDevice = await SyncProfileOnSecondDeviceAsync(device);

        using var confirmation = await device.SetDisplayNameAsync(device.DisplayName);

        Assert.Equal(HttpStatusCode.OK, confirmation.StatusCode);
        Assert.Equal(
            new UserResponse(device.AccountId, device.DisplayName, DisplayNameConfirmed: true),
            await confirmation.Content.ReadFromJsonAsync<UserResponse>(TestContext.Current.CancellationToken)
        );
        var user = await ReadUserAsync(api, device.AccountId);
        Assert.Equal(
            ((DateTimeOffset?)api.TimeProvider.GetUtcNow(), (DateOnly?)null, (int?)null),
            (user.DisplayNameConfirmedAt, user.DisplayNameChangedOn, user.DisplayNameChangeCount)
        );
        Assert.Equal(ConfirmedProfileJson(device.DisplayName), await ReadProfileChangeAsync(secondDevice));
        using var change = await device.SetDisplayNameAsync("Anna");
        Assert.Equal(HttpStatusCode.OK, change.StatusCode);
    }

    [Fact]
    public async Task PutDisplayName_EmojiSequenceWithOuterSpaces_StoresTrimmedName()
    {
        const string family = "\U0001F469\u200D\U0001F469\u200D\U0001F467";
        const string englandFlag = "\U0001F3F4\U000E0067\U000E0062\U000E0065\U000E006E\U000E0067\U000E007F";
        const string displayName = $"Anna {family}{englandFlag}";
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SyncTestDevice.SignInAsync(api);

        using var response = await device.SetDisplayNameAsync($"\u00A0 {displayName}\u2003 ");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        var user = await response.Content.ReadFromJsonAsync<UserResponse>(TestContext.Current.CancellationToken);
        Assert.Equal(displayName, user?.DisplayName);
        Assert.Equal(displayName, (await ReadUserAsync(api, device.AccountId)).DisplayName);
    }

    [Theory]
    [InlineData("a", 'a')]
    [InlineData("\u03B1\u0313\u0300\u0345", '\u1F82')]
    public async Task PutDisplayName_FortyCharactersWithOuterSpaces_StoresTrimmedAndNormalizedName(string character, char storedCharacter)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SyncTestDevice.SignInAsync(api);

        using var response = await device.SetDisplayNameAsync($"  {string.Concat(Enumerable.Repeat(character, 40))} ");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal(new string(storedCharacter, 40), (await ReadUserAsync(api, device.AccountId)).DisplayName);
    }

    [Theory]
    [MemberData(nameof(InvalidDisplayNames))]
    public async Task PutDisplayName_InvalidName_RejectsWithReasonAndChangesNothing(string displayName, string expectedReason)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SyncTestDevice.SignInAsync(api);
        var userBefore = await ReadUserAsync(api, device.AccountId);
        var profileBefore = await ReadProfileAsync(api, device.PersonalScopeId);
        var scopeVersionsBefore = await ReadOwnedScopeVersionsAsync(api, device.AccountId);

        using var response = await device.SetDisplayNameAsync(displayName);

        var problem = await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.DisplayNameInvalid);
        Assert.Equal(expectedReason, problem.GetProperty("reason").GetString());
        var userAfter = await ReadUserAsync(api, device.AccountId);
        Assert.Equal(
            (userBefore.DisplayName, userBefore.DisplayNameConfirmedAt, userBefore.DisplayNameChangedOn, userBefore.DisplayNameChangeCount),
            (userAfter.DisplayName, userAfter.DisplayNameConfirmedAt, userAfter.DisplayNameChangedOn, userAfter.DisplayNameChangeCount)
        );
        Assert.Equal(profileBefore, await ReadProfileAsync(api, device.PersonalScopeId));
        Assert.Equal(scopeVersionsBefore, await ReadOwnedScopeVersionsAsync(api, device.AccountId));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("{}")]
    [InlineData("""{"displayName":null}""")]
    public async Task PutDisplayName_MissingDisplayName_ReturnsInvalidRequest(string? body)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SyncTestDevice.SignInAsync(api, firstSync: false);

        using var response = await device.PutDisplayNameAsync(body is null ? null : new StringContent(body, Encoding.UTF8, "application/json"));

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    [Fact]
    public async Task PutDisplayName_ActiveAndFormerEntries_RenamesActiveOnly()
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var now = api.TimeProvider.GetUtcNow();
        var device = await SyncTestDevice.SignInAsync(api);
        var owner = await SyncTestDevice.SignInAsync(api);
        var activeBoardId = Guid.NewGuid();
        var formerBoardId = Guid.NewGuid();
        await owner.ApplyAllAsync(owner.CreateBoard(activeBoardId, now, "board"), owner.CreateBoard(formerBoardId, now, "board"));
        var activeEntryId = await SharingSteps.AddMemberAsync(api, owner, device, activeBoardId);
        var (formerEntryId, _) = await SharingSteps.AddFormerMemberAsync(api, owner, device, formerBoardId);
        var activeBoard = await SharedScopeQueries.ReadScopeAsync(api, activeBoardId);
        Assert.NotNull(activeBoard);
        var formerBoard = await SharedScopeQueries.ReadScopeAsync(api, formerBoardId);
        Assert.NotNull(formerBoard);

        using var response = await device.SetDisplayNameAsync("Anna");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("Anna", Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, activeBoardId), entry => entry.Id == activeEntryId).Name);
        Assert.Equal(
            device.DisplayName,
            Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, formerBoardId), entry => entry.Id == formerEntryId).Name
        );
        Assert.Equal(activeBoard.Version + 1, (await SharedScopeQueries.ReadScopeAsync(api, activeBoardId))?.Version);
        Assert.Equal(formerBoard.Version, (await SharedScopeQueries.ReadScopeAsync(api, formerBoardId))?.Version);
        Assert.Contains(
            new SyncMember(activeEntryId, "Anna", "member", "active", false, OwnershipOffered: false),
            Assert.Single((await owner.SyncAllAsync()).Scopes, block => block.ScopeId == activeBoardId).Members
        );
    }

    [Fact]
    public async Task PutDisplayName_AboveDailyLimit_RejectsWithNextChangeAtUntilNextUtcDay()
    {
        var nextUtcDay = new DateTimeOffset(2026, 1, 2, 0, 0, 0, TimeSpan.Zero);
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:MaxDisplayNameChangesPerDay"] = "2" }
        );
        var device = await SyncTestDevice.SignInAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromHours(15));
        foreach (var displayName in new[] { "Anna", "Berta" })
        {
            using var change = await device.SetDisplayNameAsync(displayName);
            Assert.Equal(HttpStatusCode.OK, change.StatusCode);
        }

        api.TimeProvider.SetUtcNow(nextUtcDay.AddMilliseconds(-1));

        using var rejection = await device.SetDisplayNameAsync("Clara");

        var problem = await SyncTestDevice.AssertProblemAsync(
            rejection,
            HttpStatusCode.Conflict,
            TestProblemTypes.DisplayNameChangeLimitReached
        );
        Assert.Equal(nextUtcDay.ToUnixTimeMilliseconds(), problem.GetProperty("nextChangeAt").GetInt64());
        Assert.Equal("Berta", (await ReadUserAsync(api, device.AccountId)).DisplayName);
        api.TimeProvider.SetUtcNow(nextUtcDay);
        using var nextDayChange = await device.SetDisplayNameAsync("Clara");
        Assert.Equal(HttpStatusCode.OK, nextDayChange.StatusCode);
        var user = await ReadUserAsync(api, device.AccountId);
        Assert.Equal(
            ("Clara", (DateOnly?)new DateOnly(2026, 1, 2), (int?)1),
            (user.DisplayName, user.DisplayNameChangedOn, user.DisplayNameChangeCount)
        );
    }

    [Fact]
    public async Task PutDisplayName_RequestTimeBeforeDayOfLastChange_CountsOnThatDay()
    {
        var nextUtcDay = new DateTimeOffset(2026, 1, 2, 0, 0, 0, TimeSpan.Zero);
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:MaxDisplayNameChangesPerDay"] = "2" }
        );
        var device = await SyncTestDevice.SignInAsync(api);
        api.TimeProvider.SetUtcNow(nextUtcDay);
        using (var nextDayChange = await device.SetDisplayNameAsync("Anna"))
        {
            Assert.Equal(HttpStatusCode.OK, nextDayChange.StatusCode);
        }

        // Stands for a request that read the clock before the change on the next UTC day committed
        api.TimeProvider.AdjustTime(nextUtcDay.AddMilliseconds(-1));

        using var lateChange = await device.SetDisplayNameAsync("Berta");

        Assert.Equal(HttpStatusCode.OK, lateChange.StatusCode);
        var user = await ReadUserAsync(api, device.AccountId);
        Assert.Equal(
            ("Berta", (DateOnly?)new DateOnly(2026, 1, 2), (int?)2),
            (user.DisplayName, user.DisplayNameChangedOn, user.DisplayNameChangeCount)
        );
        using var rejection = await device.SetDisplayNameAsync("Clara");
        var problem = await SyncTestDevice.AssertProblemAsync(
            rejection,
            HttpStatusCode.Conflict,
            TestProblemTypes.DisplayNameChangeLimitReached
        );
        Assert.Equal(nextUtcDay.AddDays(1).ToUnixTimeMilliseconds(), problem.GetProperty("nextChangeAt").GetInt64());
    }

    [Fact]
    public async Task PutDisplayName_MarkedAccount_ReturnsAccountGone()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SyncTestDevice.SignInAsync(api);
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        Assert.Equal(HttpStatusCode.BadGateway, await DeleteMeAsync(api, TestTokens.Create(device.AuthUserId)));

        using var response = await device.SetDisplayNameAsync("Anna");

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        var user = await ReadUserAsync(api, device.AccountId);
        Assert.Equal((device.DisplayName, (DateTimeOffset?)null), (user.DisplayName, user.DisplayNameConfirmedAt));
    }

    [Fact]
    public async Task PutDisplayName_ScopeLockedDuringPropagation_ReturnsServiceUnavailableAndRetryCompletes()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:01", ["Database:MaxRetryDelay"] = "00:00:00.100" },
            testDataTypes: true
        );
        var now = api.TimeProvider.GetUtcNow();
        var device = await SyncTestDevice.SignInAsync(api);
        var owner = await SyncTestDevice.SignInAsync(api);
        var boardId = Guid.NewGuid();
        await owner.ApplyAllAsync(owner.CreateBoard(boardId, now, "board"));
        var administration = new DatabaseAdministration(connectionString);
        var entryId = await SharingSteps.AddMemberAsync(api, owner, device, boardId);
        await using (await administration.LockScopeRowAsync(boardId))
        {
            using var lockedResponse = await device.SetDisplayNameAsync("Anna");

            await SyncTestDevice.AssertProblemAsync(lockedResponse, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
            Assert.NotNull(lockedResponse.Headers.RetryAfter);
        }

        Assert.Equal("Anna", (await ReadUserAsync(api, device.AccountId)).DisplayName);
        Assert.Equal(device.DisplayName, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => entry.Id == entryId).Name);

        using var retryResponse = await device.SetDisplayNameAsync("Anna");

        Assert.Equal(HttpStatusCode.OK, retryResponse.StatusCode);
        Assert.Equal("Anna", Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => entry.Id == entryId).Name);
        Assert.Equal(1, (await ReadUserAsync(api, device.AccountId)).DisplayNameChangeCount);
    }

    [Fact]
    public async Task PutDisplayName_MemberRenamed_OtherMembersDevicesSeeNewNameOnTheirRecords()
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        var otherMember = await SyncTestDevice.SignInAsync(api);
        var memberId = await SharingSteps.AddMemberAsync(api, owner, member, boardId);
        await SharingSteps.AddMemberAsync(api, owner, otherMember, boardId);
        var cardId = Guid.NewGuid();
        await member.ApplyAllAsync(member.CreateCard(boardId, cardId, api.TimeProvider.GetUtcNow(), "card"));
        SyncTestDevice[] otherDevices = [owner, otherMember];
        foreach (var device in otherDevices)
        {
            var block = Assert.Single((await device.SyncAllAsync()).Scopes, block => block.ScopeId == boardId);
            Assert.Equal(memberId, Assert.Single(block.Records, record => record.Id == cardId).Fields.GetProperty("changedBy").GetGuid());
        }

        using var response = await member.SetDisplayNameAsync("Anna");

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        foreach (var device in otherDevices)
        {
            Assert.Contains(
                new SyncMember(memberId, "Anna", "member", "active", IsOwn: false, OwnershipOffered: false),
                Assert.Single((await device.SyncAllAsync()).Scopes, block => block.ScopeId == boardId).Members
            );
        }
    }

    [Fact]
    public async Task PutDisplayName_TwoRenamesInQuickSuccession_EndWithLatestName()
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        var memberId = await SharingSteps.AddMemberAsync(api, owner, member, boardId);
        var administration = new DatabaseAdministration(connectionString);
        Task<HttpResponseMessage> firstRename;
        Task<HttpResponseMessage> secondRename;
        await using (await administration.LockScopeRowAsync(boardId))
        {
            // The first rename waits for the scope in its propagation, holding the personal scope the second one needs
            firstRename = member.SetDisplayNameAsync("Anna");
            await administration.WaitForLockWaitersAsync(1);
            secondRename = member.SetDisplayNameAsync("Berta");
            await administration.WaitForLockWaitersAsync(2);
        }

        using var firstResponse = await firstRename;
        using var secondResponse = await secondRename;

        Assert.Equal(HttpStatusCode.OK, firstResponse.StatusCode);
        Assert.Equal(HttpStatusCode.OK, secondResponse.StatusCode);
        Assert.Equal("Berta", (await ReadUserAsync(api, member.AccountId)).DisplayName);
        Assert.Equal("Berta", Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => entry.Id == memberId).Name);
    }

    [Fact]
    public async Task DeleteMe_ExistingUser_DeletesUserAndAuthUser()
    {
        const string authUserId = "AuthUser0000000000000000000001";
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(authUserId);

        var statusCode = await DeleteMeAsync(api, TestTokens.Create(authUserId));

        Assert.Equal(HttpStatusCode.NoContent, statusCode);
        Assert.Empty(await ReadUsersAsync(api));
        Assert.Equal([authUserId, authUserId], (await ReadDeletedUsersAsync(api)).Select(deletedUser => deletedUser.AuthUserId));
        var request = Assert.Single(api.AuthService.Requests);
        Assert.Equal(HttpMethod.Post, request.Method);
        Assert.Equal("/service/delete-user", request.Path);
        Assert.Equal($"Bearer {ApiHost.AuthServiceKey}", request.Authorization);
        Assert.NotNull(request.Body);
        Assert.Equal(
            new Dictionary<string, string> { ["userId"] = authUserId },
            JsonSerializer.Deserialize<Dictionary<string, string>>(request.Body, JsonSerializerOptions.Web)
        );
    }

    [Fact]
    public async Task DeleteMe_AppleRevocationFailed_DeletesUserAndReportsFailure()
    {
        const string authUserId = "AuthUser0000000000000000000001";
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(authUserId);
        api.AuthService.ResponseStatusCode = HttpStatusCode.OK;
        api.AuthService.ResponseBody = """{"appleRevocationFailed":true}""";

        using var response = await SendAsync(api, HttpMethod.Delete, TestTokens.Create(authUserId));

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal(
            """{"appleRevocationFailed":true}""",
            await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken)
        );
        Assert.Empty(await ReadUsersAsync(api));
        Assert.Equal([authUserId, authUserId], (await ReadDeletedUsersAsync(api)).Select(deletedUser => deletedUser.AuthUserId));
    }

    [Theory]
    [InlineData("")]
    [InlineData("not json")]
    [InlineData("null")]
    [InlineData("""{"appleRevocationFailed":"true"}""")]
    [InlineData("""{"appleRevocationFailed":false}""")]
    public async Task DeleteMe_AuthServiceBodyWithoutReadableFailure_DeletesUserAndReturnsNoContent(string authServiceBody)
    {
        const string authUserId = "AuthUser0000000000000000000001";
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(authUserId);
        api.AuthService.ResponseStatusCode = HttpStatusCode.OK;
        api.AuthService.ResponseBody = authServiceBody;

        var statusCode = await DeleteMeAsync(api, TestTokens.Create(authUserId));

        Assert.Equal(HttpStatusCode.NoContent, statusCode);
        Assert.Empty(await ReadUsersAsync(api));
    }

    [Fact]
    public async Task DeleteMe_OwnerWithMembersAndOpenOffer_ScopeGoneAndMembersGetRemovedNotByOwnAccount()
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var recipient = await SyncTestDevice.SignInAsync(api);
        var member = await SyncTestDevice.SignInAsync(api);
        var recipientId = await SharingSteps.AddMemberAsync(api, owner, recipient, boardId);
        await SharingSteps.AddMemberAsync(api, owner, member, boardId);
        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        await recipient.SyncAllAsync();
        await member.SyncAllAsync();

        var statusCode = await DeleteMeAsync(api, TestTokens.Create(owner.AuthUserId));

        Assert.Equal(HttpStatusCode.NoContent, statusCode);
        Assert.Null(await SharedScopeQueries.ReadScopeAsync(api, boardId));
        Assert.Empty(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId));
        foreach (var device in new[] { recipient, member })
        {
            var response = await device.SyncAllAsync();
            Assert.DoesNotContain(response.Scopes, block => block.ScopeId == boardId);
            Assert.Equal(new SyncRemovedScope(boardId, RemovedByOwnAccount: false), Assert.Single(response.RemovedScopes));
        }

        Assert.Equal(0, await SharedScopeQueries.CountActiveEntriesWithoutAccountAsync(api));
    }

    [Fact]
    public async Task DeleteMe_MemberWithRecords_KeepsRecordsWithNameEntryFormerOthersSeeIt()
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var deletedUser = await SyncTestDevice.SignInAsync(api);
        var deletedUserEntryId = await SharingSteps.AddMemberAsync(api, owner, deletedUser, boardId);
        var cardId = Guid.NewGuid();
        await deletedUser.ApplyAllAsync(deletedUser.CreateCard(boardId, cardId, api.TimeProvider.GetUtcNow(), "milk"));
        var version = (await SharedScopeQueries.ReadScopeAsync(api, boardId))?.Version;

        var statusCode = await DeleteMeAsync(api, TestTokens.Create(deletedUser.AuthUserId));

        Assert.Equal(HttpStatusCode.NoContent, statusCode);
        Assert.Equal(owner.AccountId, Assert.Single(await ReadUsersAsync(api)).Id);
        Assert.Equal(version + 1, (await SharedScopeQueries.ReadScopeAsync(api, boardId))?.Version);
        var entry = Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => entry.Id == deletedUserEntryId);
        Assert.Equal(((Guid?)null, deletedUser.DisplayName, SyncMemberState.Former), (entry.AccountId, entry.Name, entry.State));
        var ownerBlock = Assert.Single((await owner.SyncAllAsync()).Scopes, block => block.ScopeId == boardId);
        Assert.Equal(deletedUserEntryId, Assert.Single(ownerBlock.Records, record => record.Id == cardId).Fields.GetProperty("changedBy").GetGuid());
        Assert.Contains(
            new SyncMember(deletedUserEntryId, deletedUser.DisplayName, "member", "former", IsOwn: false, OwnershipOffered: false),
            ownerBlock.Members
        );
        Assert.Equal(0, await SharedScopeQueries.CountActiveEntriesWithoutAccountAsync(api));
    }

    [Fact]
    public async Task DeleteMe_MemberWithoutRecords_RemovesEntry()
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var deletedUser = await SyncTestDevice.SignInAsync(api);
        var deletedUserEntryId = await SharingSteps.AddMemberAsync(api, owner, deletedUser, boardId);
        await owner.SyncAllAsync();
        var version = (await SharedScopeQueries.ReadScopeAsync(api, boardId))?.Version;

        var statusCode = await DeleteMeAsync(api, TestTokens.Create(deletedUser.AuthUserId));

        Assert.Equal(HttpStatusCode.NoContent, statusCode);
        Assert.Equal(version + 1, (await SharedScopeQueries.ReadScopeAsync(api, boardId))?.Version);
        Assert.Equal(owner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId)).AccountId);
        var ownerBlock = Assert.Single((await owner.SyncAllAsync()).Scopes, block => block.ScopeId == boardId);
        Assert.DoesNotContain(ownerBlock.Members, ownerBlockMember => ownerBlockMember.MemberId == deletedUserEntryId);
        Assert.Equal(0, await SharedScopeQueries.CountActiveEntriesWithoutAccountAsync(api));
    }

    [Fact]
    public async Task DeleteMe_FormerEntriesInLeftScopes_LeaveNoEntryLinkedToAccount()
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var (owner, referencedBoardId) = await SharingSteps.CreateBoardAsync(api);
        var unreferencedBoardId = Guid.NewGuid();
        await owner.ApplyAllAsync(owner.CreateBoard(unreferencedBoardId, api.TimeProvider.GetUtcNow(), "board"));
        var deletedUser = await SyncTestDevice.SignInAsync(api);
        var (referencedEntryId, _) = await SharingSteps.AddFormerMemberAsync(api, owner, deletedUser, referencedBoardId);
        var (unreferencedEntryId, cardId) = await SharingSteps.AddFormerMemberAsync(api, owner, deletedUser, unreferencedBoardId);
        await owner.ApplyAllAsync(owner.DeleteCard(unreferencedBoardId, cardId, api.TimeProvider.GetUtcNow()));
        var referencedVersion = (await SharedScopeQueries.ReadScopeAsync(api, referencedBoardId))?.Version;
        var unreferencedVersion = (await SharedScopeQueries.ReadScopeAsync(api, unreferencedBoardId))?.Version;

        var statusCode = await DeleteMeAsync(api, TestTokens.Create(deletedUser.AuthUserId));

        Assert.Equal(HttpStatusCode.NoContent, statusCode);
        var referencedEntry = Assert.Single(
            await SharedScopeQueries.ReadMemberEntriesAsync(api, referencedBoardId),
            entry => entry.Id == referencedEntryId
        );
        Assert.Equal(((Guid?)null, SyncMemberState.Former), (referencedEntry.AccountId, referencedEntry.State));
        Assert.Equal(referencedVersion, (await SharedScopeQueries.ReadScopeAsync(api, referencedBoardId))?.Version);
        Assert.DoesNotContain(await SharedScopeQueries.ReadMemberEntriesAsync(api, unreferencedBoardId), entry => entry.Id == unreferencedEntryId);
        Assert.Equal(unreferencedVersion + 1, (await SharedScopeQueries.ReadScopeAsync(api, unreferencedBoardId))?.Version);
        Assert.Equal(0, await SharedScopeQueries.CountActiveEntriesWithoutAccountAsync(api));
    }

    [Fact]
    public async Task DeleteMe_JoinAndAcceptAfterMarker_ReturnAccountGone()
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var (owner, offeredBoardId) = await SharingSteps.CreateBoardAsync(api);
        var invitingBoardId = Guid.NewGuid();
        await owner.ApplyAllAsync(owner.CreateBoard(invitingBoardId, api.TimeProvider.GetUtcNow(), "board"));
        var deletedUser = await SyncTestDevice.SignInAsync(api);
        var deletedUserEntryId = await SharingSteps.AddMemberAsync(api, owner, deletedUser, offeredBoardId);
        await owner.OfferOwnershipValidAsync(offeredBoardId, deletedUserEntryId);
        var invitation = await owner.CreateValidInvitationAsync(invitingBoardId);
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        Assert.Equal(HttpStatusCode.BadGateway, await DeleteMeAsync(api, TestTokens.Create(deletedUser.AuthUserId)));

        using var join = await deletedUser.JoinAsync(invitation.GetSecret());
        using var accept = await deletedUser.AcceptOwnershipOfferAsync(offeredBoardId);
        api.AuthService.ResponseStatusCode = HttpStatusCode.NoContent;
        var statusCode = await DeleteMeAsync(api, TestTokens.Create(deletedUser.AuthUserId));

        await SyncTestDevice.AssertProblemAsync(join, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        await SyncTestDevice.AssertProblemAsync(accept, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        Assert.Equal(HttpStatusCode.NoContent, statusCode);
        Assert.Equal(owner.AccountId, Assert.Single(await ReadUsersAsync(api)).Id);
        Assert.Equal(owner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, offeredBoardId)).AccountId);
        Assert.Equal(owner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, invitingBoardId)).AccountId);
        Assert.Equal(owner.AccountId, (await SharedScopeQueries.ReadScopeAsync(api, offeredBoardId))?.OwnerAccountId);
        Assert.Equal(0, await SharedScopeQueries.CountActiveEntriesWithoutAccountAsync(api));
    }

    [Fact]
    public async Task DeleteMe_AcceptQueuedBeforeRecipientMarker_ReturnsAccountGoneAndStoresNothing()
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var deletedUser = await SyncTestDevice.SignInAsync(api);
        var deletedUserEntryId = await SharingSteps.AddMemberAsync(api, owner, deletedUser, boardId);
        await owner.OfferOwnershipValidAsync(boardId, deletedUserEntryId);
        var operationId = Guid.NewGuid();
        var administration = new DatabaseAdministration(connectionString);
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        Task<HttpResponseMessage> accept;
        // The table lock stops the accept at its claim, after the endpoint read the marker unset, so only the core check under the personal scope lock can reject it
        await using (await administration.LockProcessedCommandsTableAsync())
        {
            accept = deletedUser.AcceptOwnershipOfferAsync(boardId, operationId);
            await administration.WaitForLockWaitersAsync(1);
            Assert.Equal(HttpStatusCode.BadGateway, await DeleteMeAsync(api, TestTokens.Create(deletedUser.AuthUserId)));
        }

        using var response = await accept;

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        Assert.Equal(owner.AccountId, (await SharedScopeQueries.ReadScopeAsync(api, boardId))?.OwnerAccountId);
        Assert.DoesNotContain(
            await TestNoteQueries.ReadProcessedCommandsAsync(api, deletedUser.AccountId),
            command => command.CommandId == operationId
        );
    }

    [Fact]
    public async Task DeleteMe_FirstJoinHoldingPersonalLock_EndsItsMembershipBeforeAuth()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:30" },
            testDataTypes: true
        );
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var invitation = await owner.CreateValidInvitationAsync(boardId);
        var deletedUser = await SyncTestDevice.SignInAsync(api, firstSync: false);
        var administration = new DatabaseAdministration(connectionString);
        Task<HttpStatusCode> deletion;
        Task<HttpResponseMessage> join;
        await using (await administration.LockScopeRowAsync(boardId))
        {
            // Without a personal scope the marker waits only for the users row, so the join creates it and reads the marker unset
            await using (await administration.BeginLastRequestUpdateAsync(deletedUser.AccountId, new DateOnly(2026, 1, 1)))
            {
                deletion = DeleteMeAsync(api, TestTokens.Create(deletedUser.AuthUserId));
                await administration.WaitForLockWaitersAsync(1);
                join = deletedUser.JoinAsync(invitation.GetSecret());
                await administration.WaitForLockWaitersAsync(2);
            }

            await WaitForDeletionMarkerAsync(api, deletedUser.AccountId);
            await administration.WaitForLockWaitersAsync(2);
        }

        using var response = await join;

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, await deletion);
        Assert.Equal(owner.AccountId, Assert.Single(await ReadUsersAsync(api)).Id);
        Assert.Equal(owner.AccountId, Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId)).AccountId);
        Assert.Equal(0, await SharedScopeQueries.CountActiveEntriesWithoutAccountAsync(api));
    }

    [Fact]
    public async Task DeleteMe_AcceptQueuedBeforeOwnerDeletion_KeepsScopeAndEndsOwnerMembership()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:30" },
            testDataTypes: true
        );
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var ownerEntryId = Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId)).Id;
        var cardId = Guid.NewGuid();
        await owner.ApplyAllAsync(owner.CreateCard(boardId, cardId, api.TimeProvider.GetUtcNow(), "milk"));
        var recipient = await SyncTestDevice.SignInAsync(api);
        var recipientId = await SharingSteps.AddMemberAsync(api, owner, recipient, boardId);
        await owner.OfferOwnershipValidAsync(boardId, recipientId);
        var administration = new DatabaseAdministration(connectionString);
        Task<HttpResponseMessage> accept;
        Task<HttpStatusCode> deletion;
        // The table lock stops the accept only at its write, after it read the owner's marker unset and while it holds the board's row lock, so the deletion waits at its scope lock after the marker and then finds the new owner
        await using (await administration.LockScopesTableAsync())
        {
            accept = recipient.AcceptOwnershipOfferAsync(boardId);
            await administration.WaitForLockWaitersAsync(1);
            deletion = DeleteMeAsync(api, TestTokens.Create(owner.AuthUserId));
            await administration.WaitForLockWaitersAsync(2);
        }

        using var response = await accept;

        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        Assert.Equal(HttpStatusCode.NoContent, await deletion);
        Assert.Equal(recipient.AccountId, (await SharedScopeQueries.ReadScopeAsync(api, boardId))?.OwnerAccountId);
        Assert.Equal(
            new (Guid, Guid?, string, SyncMemberState)[]
            {
                (ownerEntryId, null, "member", SyncMemberState.Former),
                (recipientId, recipient.AccountId, "owner", SyncMemberState.Active),
            },
            (await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId)).Select(entry => (entry.Id, entry.AccountId, entry.Role, entry.State))
        );
        Assert.NotNull(await SharedScopeQueries.ReadCardAsync(api, cardId));
        Assert.Equal(0, await SharedScopeQueries.CountActiveEntriesWithoutAccountAsync(api));
    }

    [Fact]
    public async Task DeleteMe_ScopeLockedPastTimeout_ReturnsServiceUnavailableAndKeepsAccountMarked()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:01", ["Database:MaxRetryDelay"] = "00:00:00.100" },
            testDataTypes: true
        );
        var (owner, boardId) = await SharingSteps.CreateBoardAsync(api);
        var deletedUser = await SyncTestDevice.SignInAsync(api);
        var deletedUserEntryId = await SharingSteps.AddMemberAsync(api, owner, deletedUser, boardId);
        await using (await new DatabaseAdministration(connectionString).LockScopeRowAsync(boardId))
        {
            using var response = await SendAsync(api, HttpMethod.Delete, TestTokens.Create(deletedUser.AuthUserId));

            await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
            Assert.NotNull(response.Headers.RetryAfter);
        }

        Assert.NotNull(Assert.Single(await ReadUsersAsync(api), user => user.Id == deletedUser.AccountId).DeletionStartedAt);
        var deletedUserEntry = Assert.Single(await SharedScopeQueries.ReadMemberEntriesAsync(api, boardId), entry => entry.Id == deletedUserEntryId);
        Assert.Equal((deletedUser.AccountId, SyncMemberState.Active), (deletedUserEntry.AccountId, deletedUserEntry.State));
        Assert.Empty(api.AuthService.Requests);
    }

    [Fact]
    public async Task DeleteMe_AuthServiceFails_AllowsRetryWithSameToken()
    {
        const string authUserId = "AuthUser0000000000000000000001";
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(authUserId);
        var token = TestTokens.Create(authUserId);
        api.AuthService.ResponseStatusCode = HttpStatusCode.InternalServerError;
        Assert.Equal(HttpStatusCode.BadGateway, await DeleteMeAsync(api, token));
        api.AuthService.ResponseStatusCode = HttpStatusCode.NoContent;

        var statusCode = await DeleteMeAsync(api, token);

        Assert.Equal(HttpStatusCode.NoContent, statusCode);
        Assert.Equal(2, api.AuthService.Requests.Count);
        Assert.Empty(await ReadUsersAsync(api));
    }

    [Theory]
    [MemberData(nameof(AuthServiceTransportFailures))]
    public async Task DeleteMe_AuthServiceDoesNotAnswer_AllowsRetryWithSameToken(Exception transportFailure)
    {
        const string authUserId = "AuthUser0000000000000000000001";
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(authUserId);
        var token = TestTokens.Create(authUserId);
        api.AuthService.TransportFailure = transportFailure;
        Assert.Equal(HttpStatusCode.BadGateway, await DeleteMeAsync(api, token));
        api.AuthService.TransportFailure = null;

        var statusCode = await DeleteMeAsync(api, token);

        Assert.Equal(HttpStatusCode.NoContent, statusCode);
        Assert.Equal(2, api.AuthService.Requests.Count);
        Assert.Empty(await ReadUsersAsync(api));
    }

    [Theory]
    [InlineData(-1, HttpStatusCode.Unauthorized, 0)]
    [InlineData(1, HttpStatusCode.OK, 1)]
    public async Task GetMe_AfterDeletion_DependsOnIssuedAt(
        int issuedMinutesAfterDeletion,
        HttpStatusCode expectedStatusCode,
        int expectedUserCount
    )
    {
        const string authUserId = "AuthUser0000000000000000000001";
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(authUserId);
        var deletedAt = api.TimeProvider.GetUtcNow();
        await DeleteMeAsync(api, TestTokens.Create(authUserId));
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        var token = TestTokens.Create(authUserId, issuedAt: deletedAt.AddMinutes(issuedMinutesAfterDeletion));

        using var response = await SendGetMeAsync(api, token);

        Assert.Equal(expectedStatusCode, response.StatusCode);
        Assert.Equal(expectedUserCount, (await ReadUsersAsync(api)).Length);
    }

    [Fact]
    public async Task DeleteMe_OldDeletionRecords_AreRemoved()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await DeleteMeAsync(api, TestTokens.Create("AuthUser0000000000000000000001"));
        api.TimeProvider.Advance(TimeSpan.FromHours(25));

        await DeleteMeAsync(api, TestTokens.Create("AuthUser0000000000000000000002"));

        Assert.Equal(
            ["AuthUser0000000000000000000002", "AuthUser0000000000000000000002"],
            (await ReadDeletedUsersAsync(api)).Select(deletedUser => deletedUser.AuthUserId)
        );
    }

    [Fact]
    public async Task DeleteMe_WithSyncData_LeavesNoSyncDataOrBookkeeping()
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var now = api.TimeProvider.GetUtcNow();
        var device = await SyncTestDevice.SignInAsync(api);
        var otherUser = await SyncTestDevice.SignInAsync(api);
        var boardId = Guid.NewGuid();
        var deletedBoardId = Guid.NewGuid();
        var deletedNoteId = Guid.NewGuid();
        var deletedCardId = Guid.NewGuid();
        var otherNoteId = Guid.NewGuid();
        await device.ApplyAllAsync(
            device.CreateNote(Guid.NewGuid(), now, "note"),
            device.CreateNote(deletedNoteId, now, "note"),
            device.CreateBoard(boardId, now, "board"),
            device.CreateCard(boardId, Guid.NewGuid(), now, "card"),
            device.CreateCard(boardId, deletedCardId, now, "card"),
            device.CreateBoard(deletedBoardId, now, "board")
        );
        await device.ApplyAllAsync(
            device.DeleteNote(deletedNoteId, now),
            device.DeleteCard(boardId, deletedCardId, now),
            device.DeleteBoard(deletedBoardId, now)
        );
        await otherUser.ApplyAllAsync(otherUser.CreateNote(otherNoteId, now, "note"));
        var listId = Guid.NewGuid();
        await otherUser.SyncShoppingAsync(otherUser.CreateList(listId, now, "list"));
        await SharingSteps.AddMemberAsync(api, otherUser, device, listId);
        await ItemRefinementSteps.AddRawItemAsync(api, otherUser, listId);
        await ItemRefinementSteps.AddRawItemAsync(api, device, listId);
        await ItemRefinementSteps.RunAsync(api);
        Assert.Equal(2, (await ItemRefinementSteps.ReadRefinementsAsync(api)).Count);
        Guid[] scopeIds = [device.PersonalScopeId, boardId];

        var statusCode = await DeleteMeAsync(api, TestTokens.Create(device.AuthUserId));

        Assert.Equal(HttpStatusCode.NoContent, statusCode);
        Assert.Equal(otherUser.AccountId, Assert.Single(await ReadUsersAsync(api)).Id);
        var cancellationToken = TestContext.Current.CancellationToken;
        Assert.Equal(
            (0, 0, 0, 0, 0, 0, 0),
            await api.QueryDatabaseAsync(async context =>
                (
                    await context.Set<SyncScope>().CountAsync(scope => scope.OwnerAccountId == device.AccountId || scopeIds.Contains(scope.Id), cancellationToken),
                    await context
                        .Set<SyncMemberEntry>()
                        .CountAsync(entry => entry.AccountId == device.AccountId || scopeIds.Contains(entry.ScopeId), cancellationToken),
                    await context.Set<SyncTombstone>().CountAsync(tombstone => scopeIds.Contains(tombstone.ScopeId), cancellationToken),
                    await context.Set<ProcessedSyncCommand>().CountAsync(command => command.AccountId == device.AccountId, cancellationToken),
                    await context.Set<TestNote>().CountAsync(note => scopeIds.Contains(note.ScopeId), cancellationToken),
                    await context.Set<TestBoard>().CountAsync(board => scopeIds.Contains(board.ScopeId), cancellationToken),
                    await context.Set<TestCard>().CountAsync(card => scopeIds.Contains(card.ScopeId), cancellationToken)
                )
            )
        );
        // The order itself ends with the next round
        Assert.Equal([null, otherUser.AccountId], (await ItemRefinementSteps.ReadRefinementsAsync(api)).Select(refinement => refinement.AccountId).Order());
        Assert.Empty((await CreditQueries.ReadAsync(api, device.AccountId)).Bookings);
        Assert.Equal("note", await TestNoteQueries.ReadTitleAsync(api, otherNoteId));
        Assert.NotEmpty(await TestNoteQueries.ReadProcessedCommandsAsync(api, otherUser.AccountId));
    }

    [Fact]
    public async Task DeleteMe_AuthServiceFails_KeepsAccountMarkedWithoutOwnSharedScopes()
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var now = api.TimeProvider.GetUtcNow();
        var device = await SyncTestDevice.SignInAsync(api);
        var boardId = Guid.NewGuid();
        var noteId = Guid.NewGuid();
        await device.ApplyAllAsync(device.CreateBoard(boardId, now, "board"), device.CreateNote(noteId, now, "note"));
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;

        var statusCode = await DeleteMeAsync(api, TestTokens.Create(device.AuthUserId));

        Assert.Equal(HttpStatusCode.BadGateway, statusCode);
        var user = Assert.Single(await ReadUsersAsync(api));
        Assert.Equal(DateTimeOffset.FromUnixTimeMilliseconds(now.ToUnixTimeMilliseconds()), user.DeletionStartedAt);
        Assert.Null(await SharedScopeQueries.ReadScopeAsync(api, boardId));
        Assert.NotNull(await SharedScopeQueries.ReadScopeAsync(api, device.PersonalScopeId));
        Assert.Equal("note", await TestNoteQueries.ReadTitleAsync(api, noteId));
        Assert.Single(await ReadDeletedUsersAsync(api));
        Assert.Single(api.AuthService.Requests);
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task DeleteMe_SecondDeviceSyncs_GetsAccountGoneAndNoAccountIsCreated(bool authServiceFails)
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var device = await SyncTestDevice.SignInAsync(api);
        var secondDevice = device.OtherDevice();
        await secondDevice.SyncAllAsync();
        var boardId = Guid.NewGuid();
        var create = secondDevice.CreateBoard(boardId, api.TimeProvider.GetUtcNow(), "board");
        if (authServiceFails)
        {
            api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        }

        Assert.Equal(
            authServiceFails ? HttpStatusCode.BadGateway : HttpStatusCode.NoContent,
            await DeleteMeAsync(api, TestTokens.Create(device.AuthUserId))
        );

        using var response = await secondDevice.SendAsync(
            JsonContent.Create(secondDevice.CreateBody(SyncTestDevice.AllDataTypes, [create])),
            secondDevice.DeviceId.ToString()
        );

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        Assert.Equal(authServiceFails ? [device.AccountId] : [], (await ReadUsersAsync(api)).Select(user => user.Id));
        Assert.Null(await SharedScopeQueries.ReadScopeAsync(api, boardId));
    }

    [Fact]
    public async Task DeleteMe_RootCreateDuringDeletion_CreatesNoScope()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:30" },
            testDataTypes: true
        );
        var now = api.TimeProvider.GetUtcNow();
        var device = await SyncTestDevice.SignInAsync(api);
        var boardId = Guid.NewGuid();
        await device.ApplyAllAsync(device.CreateBoard(boardId, now, "board"));
        var newBoardId = Guid.NewGuid();
        var create = device.CreateBoard(newBoardId, now, "new board");
        var administration = new DatabaseAdministration(connectionString);
        Task<HttpStatusCode> deletion;
        await using (await administration.LockScopeRowAsync(boardId))
        {
            Task<HttpResponseMessage> rootCreate;
            await using (await administration.LockProcessedCommandsTableAsync())
            {
                rootCreate = device.SendAsync(
                    JsonContent.Create(device.CreateBody(SyncTestDevice.AllDataTypes, [create])),
                    device.DeviceId.ToString()
                );
                await administration.WaitForLockWaitersAsync(1);
                deletion = DeleteMeAsync(api, TestTokens.Create(device.AuthUserId));
                await administration.WaitForLockWaitersAsync(2);
            }

            using var response = await rootCreate;

            await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
            Assert.Null(await SharedScopeQueries.ReadScopeAsync(api, newBoardId));
            Assert.DoesNotContain(
                SyncTestCommands.GetId(create),
                (await TestNoteQueries.ReadProcessedCommandsAsync(api, device.AccountId)).Select(command => command.CommandId)
            );
            Assert.False(deletion.IsCompleted);
        }

        Assert.Equal(HttpStatusCode.NoContent, await deletion);
        Assert.Empty(await ReadUsersAsync(api));
        Assert.Null(await SharedScopeQueries.ReadScopeAsync(api, boardId));
    }

    [Fact]
    public async Task DeleteMe_RootCreateHoldingPersonalLock_DeletesItsScopeBeforeAuth()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:30" },
            testDataTypes: true
        );
        var device = await SyncTestDevice.SignInAsync(api);
        var boardId = Guid.NewGuid();
        var create = device.CreateBoard(boardId, api.TimeProvider.GetUtcNow(), "board");
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        var administration = new DatabaseAdministration(connectionString);
        Task<HttpResponseMessage> rootCreate;
        Task<HttpStatusCode> deletion;
        await using (await administration.LockScopesTableAsync())
        {
            rootCreate = device.SendAsync(
                JsonContent.Create(device.CreateBody(SyncTestDevice.AllDataTypes, [create])),
                device.DeviceId.ToString()
            );
            await administration.WaitForLockWaitersAsync(1);
            deletion = DeleteMeAsync(api, TestTokens.Create(device.AuthUserId));
            await administration.WaitForLockWaitersAsync(2);
        }

        using var response = await rootCreate;

        Assert.Equal(HttpStatusCode.BadGateway, await deletion);
        Assert.Contains(response.StatusCode, new[] { HttpStatusCode.OK, HttpStatusCode.Gone });
        Assert.Equal(
            [SyncResultStatus.Applied],
            (await TestNoteQueries.ReadProcessedCommandsAsync(api, device.AccountId))
                .Where(command => command.CommandId == SyncTestCommands.GetId(create))
                .Select(command => command.Status)
        );
        Assert.NotNull(Assert.Single(await ReadUsersAsync(api)).DeletionStartedAt);
        Assert.Null(await SharedScopeQueries.ReadScopeAsync(api, boardId));
    }

    [Fact]
    public async Task DeleteMe_RootCreateQueuedBehindMarker_CreatesNoScope()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:30" },
            testDataTypes: true
        );
        var device = await SyncTestDevice.SignInAsync(api);
        var boardId = Guid.NewGuid();
        var create = device.CreateBoard(boardId, api.TimeProvider.GetUtcNow(), "board");
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        var administration = new DatabaseAdministration(connectionString);
        Task<HttpStatusCode> deletion;
        Task<HttpResponseMessage> rootCreate;
        await using (await administration.BeginLastRequestUpdateAsync(device.AccountId, new DateOnly(2026, 1, 1)))
        {
            deletion = DeleteMeAsync(api, TestTokens.Create(device.AuthUserId));
            await administration.WaitForLockWaitersAsync(1);
            rootCreate = device.SendAsync(
                JsonContent.Create(device.CreateBody(SyncTestDevice.AllDataTypes, [create])),
                device.DeviceId.ToString()
            );
            await administration.WaitForLockWaitersAsync(2);
        }

        using var response = await rootCreate;

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Gone, TestProblemTypes.AccountGone);
        Assert.Equal(HttpStatusCode.BadGateway, await deletion);
        Assert.NotNull(Assert.Single(await ReadUsersAsync(api)).DeletionStartedAt);
        Assert.Null(await SharedScopeQueries.ReadScopeAsync(api, boardId));
        Assert.DoesNotContain(
            SyncTestCommands.GetId(create),
            (await TestNoteQueries.ReadProcessedCommandsAsync(api, device.AccountId)).Select(command => command.CommandId)
        );
    }

    [Fact]
    public async Task GetMe_MarkedAccount_CompletesDeletionAndReturnsUnauthorized()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:01", ["Database:MaxRetryDelay"] = "00:00:00.100" },
            testDataTypes: true
        );
        var (device, boardId) = await CreateMarkedAccountWithOwnedBoardAsync(api);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));

        using var response = await SendGetMeAsync(api, TestTokens.Create(device.AuthUserId, issuedAt: api.TimeProvider.GetUtcNow()));

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        Assert.Empty(await ReadUsersAsync(api));
        Assert.Null(await SharedScopeQueries.ReadScopeAsync(api, boardId));
        Assert.Null(await SharedScopeQueries.ReadScopeAsync(api, device.PersonalScopeId));
        Assert.Equal(
            0,
            await api.QueryDatabaseAsync(context =>
                context
                    .Set<ProcessedSyncCommand>()
                    .CountAsync(command => command.AccountId == device.AccountId, TestContext.Current.CancellationToken)
            )
        );
        Assert.Single(api.AuthService.Requests);
        Assert.Equal(
            api.TimeProvider.GetUtcNow(),
            (await ReadDeletedUsersAsync(api)).Max(deletedUser => deletedUser.DeletedAt)
        );
    }

    [Fact]
    public async Task GetMe_MarkedAccountAuthServiceFails_ReturnsUnauthorizedAndKeepsAccountMarked()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:01", ["Database:MaxRetryDelay"] = "00:00:00.100" },
            testDataTypes: true
        );
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        var (device, boardId) = await CreateMarkedAccountWithOwnedBoardAsync(api);
        Assert.NotNull(Assert.Single(await ReadUsersAsync(api)).DeletionStartedAt);
        Assert.NotNull(await SharedScopeQueries.ReadScopeAsync(api, boardId));
        Assert.Empty(api.AuthService.Requests);
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));

        using var response = await SendGetMeAsync(api, TestTokens.Create(device.AuthUserId, issuedAt: api.TimeProvider.GetUtcNow()));

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        Assert.NotNull(Assert.Single(await ReadUsersAsync(api)).DeletionStartedAt);
        Assert.Null(await SharedScopeQueries.ReadScopeAsync(api, boardId));
        Assert.Single(api.AuthService.Requests);
    }

    [Fact]
    public async Task GetMe_MarkedAccountScopeLockedPastTimeout_ReturnsServiceUnavailableAndKeepsAccountMarked()
    {
        await using var api = await ApiHost.StartAsync(
            connectionString,
            new Dictionary<string, string?> { ["Sync:LockTimeout"] = "00:00:01", ["Database:MaxRetryDelay"] = "00:00:00.100" },
            testDataTypes: true
        );
        var (device, boardId) = await CreateMarkedAccountWithOwnedBoardAsync(api);
        await using (await new DatabaseAdministration(connectionString).LockScopeRowAsync(boardId))
        {
            using var response = await SendGetMeAsync(api, TestTokens.Create(device.AuthUserId));

            await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
            Assert.NotNull(response.Headers.RetryAfter);
        }

        Assert.NotNull(Assert.Single(await ReadUsersAsync(api)).DeletionStartedAt);
        Assert.NotNull(await SharedScopeQueries.ReadScopeAsync(api, boardId));
        Assert.Empty(api.AuthService.Requests);
    }

    [Fact]
    public async Task GetMe_TokenIssuedWhileMarked_AfterCompletion_ReturnsUnauthorizedAndCreatesNoAccount()
    {
        const string authUserId = "AuthUser0000000000000000000001";
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(authUserId);
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;
        Assert.Equal(HttpStatusCode.BadGateway, await DeleteMeAsync(api, TestTokens.Create(authUserId)));
        api.AuthService.ResponseStatusCode = HttpStatusCode.NoContent;
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        var tokenIssuedWhileMarked = TestTokens.Create(authUserId, issuedAt: api.TimeProvider.GetUtcNow());
        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));
        using (var completion = await SendGetMeAsync(api, tokenIssuedWhileMarked))
        {
            Assert.Equal(HttpStatusCode.Unauthorized, completion.StatusCode);
        }

        api.TimeProvider.Advance(TimeSpan.FromMinutes(1));

        using var response = await SendGetMeAsync(api, tokenIssuedWhileMarked);

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        Assert.Empty(await ReadUsersAsync(api));
    }

    [Fact]
    public async Task UserRowDeletion_OwnedSharedScopeWithMemberEntries_CascadesWithoutError()
    {
        await using var api = await ApiHost.StartAsync(connectionString, testDataTypes: true);
        var now = api.TimeProvider.GetUtcNow();
        var deletedUser = await SyncTestDevice.SignInAsync(api);
        var otherUser = await SyncTestDevice.SignInAsync(api);
        var ownBoardId = Guid.NewGuid();
        var cardId = Guid.NewGuid();
        await deletedUser.ApplyAllAsync(deletedUser.CreateBoard(ownBoardId, now, "board"), deletedUser.CreateCard(ownBoardId, cardId, now, "milk"));
        var administration = new DatabaseAdministration(connectionString);
        await SharingSteps.AddMemberAsync(api, deletedUser, otherUser, ownBoardId);

        await using (var deletion = await administration.BeginUserDeletionAsync(deletedUser.AccountId))
        {
            await deletion.CommitAsync();
        }

        Assert.Equal(otherUser.AccountId, Assert.Single(await ReadUsersAsync(api)).Id);
        Assert.Null(await SharedScopeQueries.ReadScopeAsync(api, ownBoardId));
        Assert.Empty(await SharedScopeQueries.ReadMemberEntriesAsync(api, ownBoardId));
        Assert.Null(await SharedScopeQueries.ReadCardAsync(api, cardId));
    }

    private async Task<(SyncTestDevice Device, Guid BoardId)> CreateMarkedAccountWithOwnedBoardAsync(ApiHost api)
    {
        var device = await SyncTestDevice.SignInAsync(api);
        var boardId = Guid.NewGuid();
        await device.ApplyAllAsync(device.CreateBoard(boardId, api.TimeProvider.GetUtcNow(), "board"));
        await using (await new DatabaseAdministration(connectionString).LockScopeRowAsync(boardId))
        {
            Assert.Equal(HttpStatusCode.ServiceUnavailable, await DeleteMeAsync(api, TestTokens.Create(device.AuthUserId)));
        }

        return (device, boardId);
    }

    private static Task<HttpResponseMessage> SendGetMeAsync(ApiHost api, string token) => SendAsync(api, HttpMethod.Get, token);

    private static async Task<HttpStatusCode> DeleteMeAsync(ApiHost api, string token)
    {
        using var response = await SendAsync(api, HttpMethod.Delete, token);
        return response.StatusCode;
    }

    private static async Task<HttpStatusCode> SignInAndRequestAdminAccessAsync(ApiHost api, string token)
    {
        using var signInResponse = await SendGetMeAsync(api, token);
        Assert.Equal(HttpStatusCode.OK, signInResponse.StatusCode);
        using var accessResponse = await SendAsync(api, HttpMethod.Get, token, "/v1/admin/access");
        return accessResponse.StatusCode;
    }

    private static async Task<HttpResponseMessage> SendAsync(ApiHost api, HttpMethod method, string token, string path = "/v1/users/me")
    {
        using var request = new HttpRequestMessage(method, path);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return await api.HttpClient.SendAsync(request, TestContext.Current.CancellationToken);
    }

    private static Task<User[]> ReadUsersAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context => context.Users.AsNoTracking().ToArrayAsync(TestContext.Current.CancellationToken));

    private static Task<User> ReadUserAsync(ApiHost api, Guid accountId) =>
        api.QueryDatabaseAsync(context =>
            context.Users.AsNoTracking().SingleAsync(user => user.Id == accountId, TestContext.Current.CancellationToken)
        );

    private static async Task WaitForDeletionMarkerAsync(ApiHost api, Guid accountId)
    {
        var start = Stopwatch.GetTimestamp();
        while ((await ReadUserAsync(api, accountId)).DeletionStartedAt is null)
        {
            Assert.True(Stopwatch.GetElapsedTime(start) < TimeSpan.FromSeconds(10), "The deletion marker was not set within 10 seconds.");
            await Task.Delay(TimeSpan.FromMilliseconds(20), TestContext.Current.CancellationToken);
        }
    }

    private static Task<(string DisplayName, bool DisplayNameConfirmed, long Version)> ReadProfileAsync(ApiHost api, Guid personalScopeId) =>
        api.QueryDatabaseAsync(async context =>
        {
            var profile = await context
                .Set<AccountProfile>()
                .AsNoTracking()
                .SingleAsync(profile => profile.Id == personalScopeId, TestContext.Current.CancellationToken);
            return (profile.DisplayName, profile.DisplayNameConfirmed, profile.Version);
        });

    private static async Task<SyncTestDevice> SyncProfileOnSecondDeviceAsync(SyncTestDevice device)
    {
        var secondDevice = device.OtherDevice();
        await secondDevice.SyncAsync([SyncTestDevice.AccountProfileDataType], []);
        return secondDevice;
    }

    private static async Task<string> ReadProfileChangeAsync(SyncTestDevice secondDevice)
    {
        var response = await secondDevice.SyncAsync([SyncTestDevice.AccountProfileDataType], []);
        var personalScope = Assert.Single(response.Scopes);
        Assert.False(personalScope.FullState);
        return Assert.Single(personalScope.Records).Fields.GetRawText();
    }

    private static async Task<(Guid ScopeId, long Version)[]> ReadOwnedScopeVersionsAsync(ApiHost api, Guid accountId)
    {
        var scopes = await api.QueryDatabaseAsync(context =>
            context
                .Set<SyncScope>()
                .Where(scope => scope.OwnerAccountId == accountId)
                .OrderBy(scope => scope.Id)
                .Select(scope => new { scope.Id, scope.Version })
                .ToListAsync(TestContext.Current.CancellationToken)
        );
        return [.. scopes.Select(scope => (scope.Id, scope.Version))];
    }

    private static string ConfirmedProfileJson(string displayName) => $$"""{"displayName":"{{displayName}}","displayNameConfirmed":true}""";

    private static Task<DeletedUser[]> ReadDeletedUsersAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context => context.DeletedUsers.AsNoTracking().ToArrayAsync(TestContext.Current.CancellationToken));
}
