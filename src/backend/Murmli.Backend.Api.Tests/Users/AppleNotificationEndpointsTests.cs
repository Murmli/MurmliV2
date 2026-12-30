using System.Net;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Api.Tests.Infrastructure;
using OpenTelemetry.Logs;

namespace Murmli.Backend.Api.Tests.Users;

public class AppleNotificationEndpointsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string AuthUserId = "AuthUser0000000000000000000001";

    private const string Payload = "invented-header.invented-claims.invented-signature";

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task Receive_WithoutToken_ForwardsPayloadWithServiceKey()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        api.AuthService.AppleNotificationResponseJson = """{"userToDelete":null}""";

        using var response = await SendAsync(api);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Empty(await response.Content.ReadAsByteArrayAsync(TestContext.Current.CancellationToken));
        var request = Assert.Single(api.AuthService.Requests);
        Assert.Equal(
            (HttpMethod.Post, "/service/apple-notification", $"Bearer {ApiHost.AuthServiceKey}"),
            (request.Method, request.Path, request.Authorization)
        );
        Assert.NotNull(request.Body);
        Assert.Equal(
            new Dictionary<string, string> { ["payload"] = Payload },
            JsonSerializer.Deserialize<Dictionary<string, string>>(request.Body)
        );
    }

    [Fact]
    public async Task Receive_UserToDelete_DeletesAccountAndAuthUser()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(AuthUserId);
        api.AuthService.AppleNotificationResponseJson = $$"""{"userToDelete":"{{AuthUserId}}"}""";

        using var response = await SendAsync(api);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.False(await HasAccountAsync(api));
        Assert.Equal(["/service/apple-notification", "/service/delete-user"], api.AuthService.Requests.Select(request => request.Path));
        Assert.Contains(AuthUserId, api.AuthService.Requests.Last().Body);
    }

    [Fact]
    public async Task Receive_NoUserToDelete_DeletesNothing()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(AuthUserId);
        api.AuthService.AppleNotificationResponseJson = """{"userToDelete":null}""";

        using var response = await SendAsync(api);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        await AssertNothingDeletedAsync(api);
    }

    [Fact]
    public async Task Receive_DeletionFails_ReturnsBadGateway()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(AuthUserId);
        api.AuthService.AppleNotificationResponseJson = $$"""{"userToDelete":"{{AuthUserId}}"}""";
        api.AuthService.ResponseStatusCode = HttpStatusCode.ServiceUnavailable;

        using var response = await SendAsync(api);

        Assert.Equal(HttpStatusCode.BadGateway, response.StatusCode);
    }

    [Fact]
    public async Task Receive_AuthServiceRejectsNotification_ReturnsBadRequestAndDeletesNothing()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        await api.GetMeAsync(AuthUserId);
        api.AuthService.ResponseStatusCode = HttpStatusCode.BadRequest;

        using var response = await SendAsync(api);

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        await AssertNothingDeletedAsync(api);
    }

    [Theory]
    [MemberData(nameof(UserEndpointsTests.AuthServiceTransportFailures), MemberType = typeof(UserEndpointsTests))]
    public async Task Receive_AuthServiceDoesNotAnswer_ReturnsBadGateway(Exception transportFailure)
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        api.AuthService.TransportFailure = transportFailure;

        using var response = await SendAsync(api);

        Assert.Equal(HttpStatusCode.BadGateway, response.StatusCode);
    }

    [Fact]
    public async Task Receive_AuthServiceFails_ReturnsBadGatewayAndLogsOnlyStatusCode()
    {
        var logRecords = new List<LogRecord>();
        await using (var api = await ApiHost.StartAsync(connectionString, logRecords: logRecords))
        {
            api.AuthService.ResponseStatusCode = HttpStatusCode.InternalServerError;

            using var response = await SendAsync(api);

            Assert.Equal(HttpStatusCode.BadGateway, response.StatusCode);
        }

        var logRecord = Assert.Single(logRecords, record => record.EventId.Id == 2018);
        Assert.Equal((LogLevel.Error, "AppleNotificationFailed"), (logRecord.LogLevel, logRecord.EventId.Name));
        Assert.Contains(new KeyValuePair<string, object?>("StatusCode", 500), logRecord.Attributes!);
        Assert.DoesNotContain(logRecords, record => record.FormattedMessage?.Contains(Payload, StringComparison.Ordinal) == true);
    }

    [Theory]
    [InlineData("")]
    [InlineData("null")]
    [InlineData("{}")]
    [InlineData("""{"payload":null}""")]
    [InlineData("""{"payload":""}""")]
    [InlineData("""{"payload":1}""")]
    [InlineData("payload")]
    public async Task Receive_BodyWithoutPayload_ReturnsBadRequestWithoutCallingAuthService(string body)
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        using var response = await api.HttpClient.PostAsync(
            "/v1/apple/notifications",
            new StringContent(body, Encoding.UTF8, "application/json"),
            TestContext.Current.CancellationToken
        );

        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Empty(api.AuthService.Requests);
    }

    [Fact]
    public async Task Receive_BodyAboveLimit_ReturnsContentTooLargeWithoutCallingAuthService()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        using var response = await api.HttpClient.PostAsJsonAsync(
            "/v1/apple/notifications",
            new { payload = new string('a', 16 * 1024) },
            TestContext.Current.CancellationToken
        );

        Assert.Equal(HttpStatusCode.RequestEntityTooLarge, response.StatusCode);
        Assert.Empty(api.AuthService.Requests);
    }

    private static Task<HttpResponseMessage> SendAsync(ApiHost api) =>
        api.HttpClient.PostAsJsonAsync("/v1/apple/notifications", new { payload = Payload }, TestContext.Current.CancellationToken);

    private static Task<bool> HasAccountAsync(ApiHost api) =>
        api.QueryDatabaseAsync(context =>
            context.Users.AnyAsync(user => user.AuthUserId == AuthUserId, TestContext.Current.CancellationToken)
        );

    private static async Task AssertNothingDeletedAsync(ApiHost api)
    {
        Assert.True(await HasAccountAsync(api));
        Assert.Equal("/service/apple-notification", Assert.Single(api.AuthService.Requests).Path);
    }
}
