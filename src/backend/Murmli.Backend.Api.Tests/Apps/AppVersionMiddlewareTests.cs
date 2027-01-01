using System.Net;
using System.Net.Http.Json;
using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Api.Tests.Infrastructure;

namespace Murmli.Backend.Api.Tests.Apps;

public class AppVersionMiddlewareTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string Minimum = "1.10.0";

    private const string TooOld = "1.9.0";

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task InvokeAsync_TooOldVersion_RejectsEveryRequestExceptTheQueryBeforeTheSignInCheck()
    {
        await using var api = await ApiHost.StartAsync(connectionString, new Dictionary<string, string?> { ["OpenApi:Enabled"] = "true" });
        var admin = await SignInAdminWithMinimumAsync(api);
        (HttpMethod Method, string Path)[] operations =
        [
            .. api.ReadOperations().Where(operation => operation.Path != AppVersionSteps.QueryPath),
            (HttpMethod.Post, AppVersionSteps.QueryPath),
            (HttpMethod.Get, "/openapi/v1.json"),
            (HttpMethod.Get, "/unknown"),
        ];
        string?[] tokens = [null, TestTokens.CreateExpired(admin.AuthUserId), TestTokens.Create(admin.AuthUserId)];

        Assert.Contains((HttpMethod.Post, "/v1/revenuecat/events"), operations);
        await Assert.AllAsync(
            operations.SelectMany(operation => tokens, (operation, token) => (operation.Method, operation.Path, Token: token)),
            request =>
                api.SendFromAppAsync(request.Method, request.Path, TooOld, token: request.Token)
                    .FailAsync(HttpStatusCode.Forbidden, TestProblemTypes.AppVersionUnsupported)
        );
        Assert.False(await api.IsSupportedAsync(TooOld));
    }

    [Theory]
    [InlineData(TooOld, false)]
    [InlineData(Minimum, true)]
    public async Task InvokeAsync_WritingRequests_ProcessesOnlyThoseOfASupportedVersion(string version, bool isSupported)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var device = await SignInAdminWithMinimumAsync(api);
        var listId = Guid.NewGuid();
        api.TimeProvider.Advance(TimeSpan.FromDays(1));
        AppVersionSteps.AddRelease(api.HttpClient.DefaultRequestHeaders, "ios", version);

        using var sync = await device.SendAsync(
            JsonContent.Create(device.CreateBody(SyncTestDevice.ShoppingDataTypes, [device.CreateList(listId, api.TimeProvider.GetUtcNow(), "Einkauf")])),
            device.DeviceId.ToString()
        );
        var eventStatusCode = await RevenueCatSteps.SendEventAsync(api, RevenueCatSteps.CreateEvent("event1", "RENEWAL"));

        var expectedStatusCode = isSupported ? HttpStatusCode.OK : HttpStatusCode.Forbidden;
        Assert.Equal((expectedStatusCode, expectedStatusCode), (sync.StatusCode, eventStatusCode));
        Assert.Equal(isSupported, await ShoppingListQueries.ReadListAsync(api, listId) is not null);
        Assert.Equal(isSupported ? 1 : 0, (await RevenueCatSteps.ReadEventsAsync(api)).Count);
        Assert.Equal(new DateOnly(2026, 1, isSupported ? 2 : 1), await ReadLastRequestOnAsync(api, device));
    }

    [Fact]
    public async Task InvokeAsync_WithoutReadableRelease_LetsTheRequestPass()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        var admin = await SignInAdminWithMinimumAsync(api);
        var token = TestTokens.Create(admin.AuthUserId);

        using var unreadable = await api.SendFromAppAsync(HttpMethod.Get, AppVersionSteps.MinimumsPath, "1.9", token: token);
        using var unreadableWithoutToken = await api.SendFromAppAsync(HttpMethod.Get, AppVersionSteps.MinimumsPath, "1.9");
        using var withoutVersion = await api.SendFromAppAsync(HttpMethod.Get, AppVersionSteps.MinimumsPath, version: null, token: token);

        Assert.Equal(
            (HttpStatusCode.OK, HttpStatusCode.Unauthorized, HttpStatusCode.OK),
            (unreadable.StatusCode, unreadableWithoutToken.StatusCode, withoutVersion.StatusCode)
        );
        await admin.ReadMinimumVersionsAsync();
        Assert.Equal(HttpStatusCode.OK, await RevenueCatSteps.SendEventAsync(api, RevenueCatSteps.CreateEvent("event1", "RENEWAL")));
    }

    [Fact]
    public async Task InvokeAsync_ReadingTheMinimumVersionsHangs_LetsTheRequestPassAfterFiveSeconds()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var hanging = new TaskCompletionSource(TaskCreationOptions.RunContinuationsAsynchronously);
        var read = new InterruptedRead("app.minimum_versions")
        {
            // Ignores the token of the query, like a server that no longer answers
            Interruption = () =>
            {
                hanging.SetResult();
                return Task.Delay(Timeout.InfiniteTimeSpan, cancellationToken);
            },
        };
        await using var api = await ApiHost.StartAsync(connectionString, interceptor: read);
        var admin = await SignInAdminWithMinimumAsync(api);
        read.StatementsUntilInterruption = 1;
        var request = api.SendFromAppAsync(HttpMethod.Get, "/v1/users/me", TooOld, token: TestTokens.Create(admin.AuthUserId));
        var query = api.SendFromAppAsync(HttpMethod.Get, AppVersionSteps.QueryPath, TooOld);
        await hanging.Task.WaitAsync(TimeSpan.FromSeconds(10), cancellationToken);
        Assert.False(request.IsCompleted);

        api.TimeProvider.Advance(TimeSpan.FromSeconds(5));

        await request.SucceedAsync();
        await query.FailAsync(HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
    }

    [Fact]
    public async Task InvokeAsync_TooOldVersionFromTheAdminOrigin_RejectsReadablyForThePage()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await SignInAdminWithMinimumAsync(api);
        api.HttpClient.DefaultRequestHeaders.Add("Origin", ApiHost.AdminOrigin);

        using var response = await api.SendFromAppAsync(HttpMethod.Get, AppVersionSteps.MinimumsPath, TooOld);

        await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.Forbidden, TestProblemTypes.AppVersionUnsupported);
        Assert.Equal([ApiHost.AdminOrigin], response.Headers.GetValues("Access-Control-Allow-Origin"));
    }

    private async Task<SyncTestDevice> SignInAdminWithMinimumAsync(ApiHost api)
    {
        var admin = await AdminSettingSteps.SignInAdminAsync(api, connectionString);
        await admin.ChangeMinimumVersionAsync(Minimum, null).SucceedAsync();
        return admin;
    }

    private static Task<DateOnly?> ReadLastRequestOnAsync(ApiHost api, SyncTestDevice device) =>
        api.QueryDatabaseAsync(context =>
            context
                .Users.Where(user => user.Id == device.AccountId)
                .Select(user => user.LastRequestOn)
                .SingleAsync(TestContext.Current.CancellationToken)
        );
}
