using System.Data.Common;
using System.Net;
using System.Net.Http.Headers;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Murmli.Backend.Api.Admin;
using Murmli.Backend.Api.Tests.Infrastructure;

namespace Murmli.Backend.Api.Tests.Apps;

public class AppVersionEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private static readonly TimeSpan FailureCacheDuration = TimeSpan.FromSeconds(10);

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    private DatabaseAdministration Administration => new(connectionString);

    public static TheoryData<string?, string?> UnreadableReleases { get; } =
        new()
        {
            { null, null },
            { null, "1.10.0" },
            { "", "1.10.0" },
            { "windows", "1.10.0" },
            { "ios", null },
            { "ios", "" },
            { "ios", "1.10" },
            { "ios", "1.10.0.0" },
            { "ios", "01.10.0" },
            { "ios", "1.10.0-beta" },
            { "ios", "1.10.0+1" },
            { "ios", "1.-10.0" },
            { "ios", "1. 10.0" },
            { "ios", "1.10.x" },
            { "ios", "1.10.2147483648" },
            { "ios", "1.10.0, 1.10.0" },
        };

    [Theory]
    [InlineData("ios", "android")]
    [InlineData("android", "ios")]
    [InlineData("iOS", "Android")]
    public async Task GetSupport_MinimumOfOnePlatform_RefusesOnlyItsOlderVersions(string platform, string otherPlatform)
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        await admin.ChangeMinimumVersionAsync("1.10.1", null, platform).SucceedAsync();

        await Assert.AllAsync(["0.11.2", "1.9.2", "1.10.0"], async version => Assert.False(await api.IsSupportedAsync(version, platform), version));
        await Assert.AllAsync(
            ["1.10.1", "1.10.2", "1.11.0", "2.0.0"],
            async version => Assert.True(await api.IsSupportedAsync(version, platform), version)
        );
        Assert.True(await api.IsSupportedAsync("0.0.0", otherPlatform));
    }

    [Theory]
    [InlineData(false)]
    [InlineData(true)]
    public async Task GetSupport_WithoutOrWithExpiredToken_AnswersWithoutLettingTheAnswerBeStored(bool sendsToken)
    {
        await using var api = await StartApiAsync();
        var token = sendsToken ? TestTokens.CreateExpired(SyncTestDevice.CreateAuthUserId()) : null;

        using var response = await api.SendFromAppAsync(HttpMethod.Get, AppVersionSteps.QueryPath, "1.10.0", token: token);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal("""{"isSupported":true}""", await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
        Assert.Equal(new CacheControlHeaderValue { NoStore = true }, response.Headers.CacheControl);
    }

    [Theory]
    [MemberData(nameof(UnreadableReleases))]
    public async Task GetSupport_MissingOrUnreadableRelease_ReturnsInvalidRequest(string? platform, string? version)
    {
        await using var api = await StartApiAsync();

        await api.SendFromAppAsync(HttpMethod.Get, AppVersionSteps.QueryPath, version, platform)
            .FailAsync(HttpStatusCode.BadRequest, TestProblemTypes.InvalidRequest);
    }

    [Fact]
    public async Task GetSupport_MinimumSetAndRemoved_AppliesOnEveryInstanceWithinTheStatedTime()
    {
        await using var api = await StartApiAsync();
        await using var otherApi = await ApiHost.StartAsync(connectionString, timeProvider: api.TimeProvider);
        var admin = await SignInAdminAsync(api);
        await AssertSupportAsync(isSupported: true);

        var change = await admin.ChangeMinimumVersionAsync("1.10.0", null).ReadBodyAsync<MinimumAppVersionListResponse>();
        api.TimeProvider.Advance(TimeSpan.FromSeconds(change.AppliesWithinSeconds));
        await AssertSupportAsync(isSupported: false);

        await admin.ChangeMinimumVersionAsync(null, "1.10.0").SucceedAsync();
        api.TimeProvider.Advance(TimeSpan.FromSeconds(change.AppliesWithinSeconds));
        await AssertSupportAsync(isSupported: true);

        async Task AssertSupportAsync(bool isSupported) =>
            Assert.Equal((isSupported, isSupported), (await api.IsSupportedAsync("1.9.0"), await otherApi.IsSupportedAsync("1.9.0")));
    }

    [Fact]
    public async Task GetSupport_ManyAtTheSameTime_ReadTheMinimumVersionsOnceUntilTheyExpire()
    {
        var reads = new MinimumVersionReads();
        await using var api = await ApiHost.StartAsync(connectionString, interceptor: reads);

        await AskOftenAsync();
        Assert.Equal(1, reads.Count);

        api.ForgetMinimumVersions();
        await AskOftenAsync();
        Assert.Equal(2, reads.Count);

        Task AskOftenAsync() => Task.WhenAll(Enumerable.Range(0, 50).Select(_ => api.IsSupportedAsync("1.9.0")));
    }

    [Fact]
    public async Task GetSupport_DatabaseUnavailable_ReturnsServiceUnavailableUntilTheNextAttempt()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        await admin.ChangeMinimumVersionAsync("1.10.0", null).SucceedAsync();
        Assert.False(await api.IsSupportedAsync("1.9.0"));
        api.ForgetMinimumVersions();
        await Administration.SetConnectionsAllowedAsync(false);

        using (var response = await api.SendFromAppAsync(HttpMethod.Get, AppVersionSteps.QueryPath, "1.9.0"))
        {
            await SyncTestDevice.AssertProblemAsync(response, HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
            Assert.NotNull(response.Headers.RetryAfter);
            Assert.True(response.Headers.CacheControl?.NoStore);
        }

        await Administration.SetConnectionsAllowedAsync(true);
        await api.SendFromAppAsync(HttpMethod.Get, AppVersionSteps.QueryPath, "1.9.0")
            .FailAsync(HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable);
        api.TimeProvider.Advance(FailureCacheDuration);
        Assert.False(await api.IsSupportedAsync("1.9.0"));
    }

    [Fact]
    public async Task GetSupport_StoredMinimumUnreadable_ReturnsServiceUnavailableForEveryPlatformUntilItIsRepaired()
    {
        await using var api = await StartApiAsync();
        var admin = await SignInAdminAsync(api);
        await admin.ChangeMinimumVersionAsync("1.10.0", null).SucceedAsync();
        await Administration.SetMinimumAppVersionAsync("android", "1.4");

        await Assert.AllAsync(
            ["android", "ios"],
            platform =>
                api.SendFromAppAsync(HttpMethod.Get, AppVersionSteps.QueryPath, "1.9.0", platform)
                    .FailAsync(HttpStatusCode.ServiceUnavailable, TestProblemTypes.ServiceUnavailable)
        );
        using (var response = await api.SendFromAppAsync(HttpMethod.Get, "/v1/users/me", "1.9.0", token: TestTokens.Create(admin.AuthUserId)))
        {
            Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        }

        Assert.Equal("1.4", (await admin.ReadMinimumVersionsAsync()).Platforms.Single(minimum => minimum.Platform == "android").MinimumVersion);
        await admin.ChangeMinimumVersionAsync("1.4.0", "1.4", "android").SucceedAsync();
        api.TimeProvider.Advance(FailureCacheDuration);

        Assert.Equal((true, false), (await api.IsSupportedAsync("1.9.0", "android"), await api.IsSupportedAsync("1.9.0")));
    }

    private Task<ApiHost> StartApiAsync() => AdminSettingSteps.StartApiAsync(connectionString);

    private Task<SyncTestDevice> SignInAdminAsync(ApiHost api) => AdminSettingSteps.SignInAdminAsync(api, connectionString);

    private sealed class MinimumVersionReads : DbCommandInterceptor
    {
        private int count;

        public int Count => count;

        public override ValueTask<InterceptionResult<DbDataReader>> ReaderExecutingAsync(
            DbCommand command,
            CommandEventData eventData,
            InterceptionResult<DbDataReader> result,
            CancellationToken cancellationToken = default
        )
        {
            if (command.CommandText.Contains("app.minimum_versions", StringComparison.Ordinal))
            {
                Interlocked.Increment(ref count);
            }

            return ValueTask.FromResult(result);
        }
    }
}
