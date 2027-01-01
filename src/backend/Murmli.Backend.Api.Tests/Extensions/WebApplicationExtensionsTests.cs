using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text.Json;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Murmli.Backend.Api.Tests.Infrastructure;

namespace Murmli.Backend.Api.Tests.Extensions;

public class WebApplicationExtensionsTests(PostgresFixture postgres) : IClassFixture<PostgresFixture>
{
    private const string DocumentPath = "/openapi/v1.json";

    private const string ProtectedPath = "/v1/users/me";

    private const string AdminAccessPath = "/v1/admin/access";

    private const string ForeignOrigin = "https://foreign.test";

    private const string AllowedOriginHeader = "Access-Control-Allow-Origin";

    private static readonly IReadOnlyDictionary<string, string?> OpenApiEnabled = new Dictionary<string, string?>
    {
        ["OpenApi:Enabled"] = "true",
    };

    private readonly string connectionString = postgres.CreateDatabaseConnectionString();

    [Fact]
    public async Task UseApi_OpenApiEnabledWithoutToken_ReturnsOk()
    {
        await using var api = await ApiHost.StartAsync(connectionString, OpenApiEnabled);

        using var response = await api.HttpClient.GetAsync(DocumentPath, TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
    }

    [Fact]
    public async Task UseApi_OpenApiEnabled_DeclaresOpenApi32()
    {
        await using var api = await ApiHost.StartAsync(connectionString, OpenApiEnabled);

        using var document = await ReadDocumentAsync(api);

        Assert.Equal("3.2.0", document.RootElement.GetProperty("openapi").GetString());
    }

    [Fact]
    public async Task UseApi_OpenApiEnabled_DescribesUserEndpoints()
    {
        await using var api = await ApiHost.StartAsync(connectionString, OpenApiEnabled);

        using var document = await ReadDocumentAsync(api);

        var userEndpoints = document.RootElement.GetProperty("paths").GetProperty("/v1/users/me");
        Assert.Equal(new[] { "200", "401", "503" }, ReadResponses(userEndpoints.GetProperty("get")));
        Assert.Equal(new[] { "200", "204", "503" }, ReadResponses(userEndpoints.GetProperty("delete")));
    }

    [Fact]
    public async Task UseApi_OpenApiEnabled_DescribesPurchaseReportButNotTheEventsOfRevenueCat()
    {
        await using var api = await ApiHost.StartAsync(connectionString, OpenApiEnabled);

        using var document = await ReadDocumentAsync(api);

        var paths = document.RootElement.GetProperty("paths");
        Assert.Equal(new[] { "200", "410", "429", "502", "503" }, ReadResponses(paths.GetProperty("/v1/users/me/purchases").GetProperty("post")));
        Assert.False(paths.TryGetProperty("/v1/revenuecat/events", out _));
    }

    [Fact]
    public async Task UseApi_OpenApiEnabled_DescribesDisplayNameEndpoint()
    {
        await using var api = await ApiHost.StartAsync(connectionString, OpenApiEnabled);

        using var document = await ReadDocumentAsync(api);

        var displayName = document.RootElement.GetProperty("paths").GetProperty("/v1/users/me/display-name").GetProperty("put");
        Assert.Contains("docs/api.md", displayName.GetProperty("description").GetString());
        Assert.True(displayName.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _));
        Assert.Equal(
            new[] { "200", "400", "403", "409", "410", "503" },
            displayName.GetProperty("responses").EnumerateObject().Select(response => response.Name).Order(StringComparer.Ordinal)
        );
        var schemas = document.RootElement.GetProperty("components").GetProperty("schemas");
        Assert.True(schemas.TryGetProperty("DisplayNameRequest", out _));
        Assert.True(schemas.TryGetProperty("UserResponse", out _));
    }

    [Fact]
    public async Task UseApi_OpenApiEnabled_DescribesSharingEndpoints()
    {
        await using var api = await ApiHost.StartAsync(connectionString, OpenApiEnabled);

        using var document = await ReadDocumentAsync(api);

        var paths = document.RootElement.GetProperty("paths");
        var invitations = paths.GetProperty("/v1/scopes/{scopeId}/invitations");
        AssertDescribedOperation(invitations.GetProperty("post"), ["200", "403", "404", "409", "410", "429", "503"]);
        AssertDescribedOperation(invitations.GetProperty("get"), ["200", "403", "404", "410", "429", "503"]);
        AssertDescribedOperation(
            paths.GetProperty("/v1/scopes/{scopeId}/invitations/{invitationId}").GetProperty("delete"),
            ["204", "403", "404", "410", "429", "503"]
        );
        var preview = paths.GetProperty("/v1/invitations/preview").GetProperty("post");
        AssertDescribedOperation(preview, ["200", "400", "404", "410", "429", "503"]);
        Assert.True(preview.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _));
        var join = paths.GetProperty("/v1/invitations/join").GetProperty("post");
        AssertDescribedOperation(join, ["200", "400", "403", "404", "409", "410", "429", "503"]);
        Assert.True(join.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _));
        var operationId = Assert.Single(join.GetProperty("parameters").EnumerateArray());
        Assert.Equal(("Murmli-Operation-Id", "header"), (operationId.GetProperty("name").GetString(), operationId.GetProperty("in").GetString()));
        var removeMember = paths.GetProperty("/v1/scopes/{scopeId}/members/{memberId}").GetProperty("delete");
        AssertDescribedOperation(removeMember, ["204", "400", "403", "404", "410", "429", "503"]);
        var leave = paths.GetProperty("/v1/scopes/{scopeId}/leave").GetProperty("post");
        AssertDescribedOperation(leave, ["204", "400", "404", "409", "410", "429", "503"]);
        var endSharing = paths.GetProperty("/v1/scopes/{scopeId}/end-sharing").GetProperty("post");
        AssertDescribedOperation(endSharing, ["204", "400", "403", "404", "410", "429", "503"]);
        var ownershipOffer = paths.GetProperty("/v1/scopes/{scopeId}/ownership-offer");
        var offerOwnership = ownershipOffer.GetProperty("put");
        AssertDescribedOperation(offerOwnership, ["204", "400", "403", "404", "409", "410", "429", "503"]);
        Assert.True(offerOwnership.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _));
        var withdrawOwnershipOffer = ownershipOffer.GetProperty("delete");
        AssertDescribedOperation(withdrawOwnershipOffer, ["204", "400", "403", "404", "410", "429", "503"]);
        var acceptOwnershipOffer = paths.GetProperty("/v1/scopes/{scopeId}/ownership-offer/accept").GetProperty("post");
        AssertDescribedOperation(acceptOwnershipOffer, ["204", "400", "403", "404", "409", "410", "429", "503"]);
        var declineOwnershipOffer = paths.GetProperty("/v1/scopes/{scopeId}/ownership-offer/decline").GetProperty("post");
        AssertDescribedOperation(declineOwnershipOffer, ["204", "400", "404", "410", "429", "503"]);
        AssertTakesOperationId(removeMember, leave, endSharing, offerOwnership, withdrawOwnershipOffer, acceptOwnershipOffer, declineOwnershipOffer);
        var schemas = document.RootElement.GetProperty("components").GetProperty("schemas");
        Assert.True(schemas.TryGetProperty("CreatedInvitationResponse", out _));
        Assert.True(schemas.TryGetProperty("InvitationListResponse", out _));
        Assert.True(schemas.TryGetProperty("InvitationSecretRequest", out _));
        Assert.True(schemas.TryGetProperty("InvitationPreviewResponse", out _));
        Assert.True(schemas.TryGetProperty("JoinResponse", out _));
        Assert.True(schemas.TryGetProperty("OwnershipOfferRequest", out _));
    }

    [Fact]
    public async Task UseApi_OpenApiEnabled_DescribesSharedSubscriptionEndpoints()
    {
        await using var api = await ApiHost.StartAsync(connectionString, OpenApiEnabled);

        using var document = await ReadDocumentAsync(api);

        var paths = document.RootElement.GetProperty("paths");
        AssertDescribedOperation(paths.GetProperty("/v1/shared-subscription").GetProperty("get"), ["200", "410", "429", "503"]);
        AssertDescribedOperation(paths.GetProperty("/v1/shared-subscription/overview").GetProperty("get"), ["200", "403", "410", "429", "503"]);
        AssertDescribedOperation(paths.GetProperty("/v1/shared-subscription/invitations").GetProperty("post"), ["200", "403", "410", "429", "503"]);
        AssertDescribedOperation(
            paths.GetProperty("/v1/shared-subscription/invitations/{invitationId}").GetProperty("delete"),
            ["204", "403", "410", "429", "503"]
        );
        var preview = paths.GetProperty("/v1/shared-subscription/invitations/preview").GetProperty("post");
        AssertDescribedOperation(preview, ["200", "400", "403", "404", "409", "410", "429", "503"]);
        Assert.True(preview.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _));
        var requestJoin = paths.GetProperty("/v1/shared-subscription/joins").GetProperty("post");
        AssertDescribedOperation(requestJoin, ["200", "400", "403", "404", "409", "410", "429", "503"]);
        Assert.True(requestJoin.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _));
        var withdrawJoin = paths.GetProperty("/v1/shared-subscription/joins/{joinId}/withdraw").GetProperty("post");
        AssertDescribedOperation(withdrawJoin, ["204", "400", "404", "410", "429", "503"]);
        var approveJoin = paths.GetProperty("/v1/shared-subscription/joins/{joinId}/approve").GetProperty("post");
        AssertDescribedOperation(approveJoin, ["204", "400", "403", "404", "409", "410", "429", "503"]);
        var declineJoin = paths.GetProperty("/v1/shared-subscription/joins/{joinId}/decline").GetProperty("post");
        AssertDescribedOperation(declineJoin, ["204", "400", "403", "404", "410", "429", "503"]);
        var removeMember = paths.GetProperty("/v1/shared-subscription/members/{memberId}").GetProperty("delete");
        AssertDescribedOperation(removeMember, ["204", "400", "403", "404", "410", "429", "503"]);
        Assert.Contains(
            removeMember.GetProperty("parameters").EnumerateArray(),
            parameter => parameter.GetProperty("in").GetString() == "query" && parameter.GetProperty("name").GetString() == "removeFromLists"
        );
        var leave = paths.GetProperty("/v1/shared-subscription/leave").GetProperty("post");
        AssertDescribedOperation(leave, ["204", "400", "409", "410", "429", "503"]);
        var offerScope = paths.GetProperty("/v1/scopes/{scopeId}/shared-subscription-offer").GetProperty("put");
        AssertDescribedOperation(offerScope, ["200", "400", "403", "404", "409", "410", "429", "503"]);
        var acceptScopeOffer = paths.GetProperty("/v1/scopes/{scopeId}/shared-subscription-offer/accept").GetProperty("post");
        AssertDescribedOperation(acceptScopeOffer, ["204", "400", "403", "404", "409", "410", "429", "503"]);
        var declineScopeOffer = paths.GetProperty("/v1/scopes/{scopeId}/shared-subscription-offer/decline").GetProperty("post");
        AssertDescribedOperation(declineScopeOffer, ["204", "400", "404", "410", "429", "503"]);
        AssertTakesOperationId(
            requestJoin,
            withdrawJoin,
            approveJoin,
            declineJoin,
            removeMember,
            leave,
            offerScope,
            acceptScopeOffer,
            declineScopeOffer
        );
    }

    [Fact]
    public async Task UseApi_OpenApiEnabled_DescribesCreditEndpoints()
    {
        await using var api = await ApiHost.StartAsync(connectionString, OpenApiEnabled);

        using var document = await ReadDocumentAsync(api);

        var paths = document.RootElement.GetProperty("paths");
        AssertDescribedOperation(paths.GetProperty("/v1/credits").GetProperty("get"), ["200", "410", "503"]);
        var listBookings = paths.GetProperty("/v1/credits/bookings").GetProperty("get");
        AssertDescribedOperation(listBookings, ["200", "400", "410", "503"]);
        var cursor = Assert.Single(listBookings.GetProperty("parameters").EnumerateArray());
        Assert.Equal(("cursor", "query"), (cursor.GetProperty("name").GetString(), cursor.GetProperty("in").GetString()));
        Assert.False(cursor.TryGetProperty("required", out var isRequired) && isRequired.GetBoolean());
        var schemas = document.RootElement.GetProperty("components").GetProperty("schemas");
        Assert.True(schemas.TryGetProperty("CreditsResponse", out _));
        Assert.True(schemas.TryGetProperty("CreditBookingListResponse", out _));
    }

    [Fact]
    public async Task UseApi_OpenApiEnabled_DescribesAdminEndpoints()
    {
        await using var api = await ApiHost.StartAsync(connectionString, OpenApiEnabled);

        using var document = await ReadDocumentAsync(api);

        var paths = document.RootElement.GetProperty("paths");
        AssertDescribedOperation(paths.GetProperty(AdminAccessPath).GetProperty("get"), ["204", "403", "503"]);
        var readChangeLog = paths.GetProperty(AdminChangeLogSteps.LogPath).GetProperty("post");
        AssertDescribedOperation(readChangeLog, ["200", "400", "403", "503"]);
        Assert.True(readChangeLog.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _));
        AssertDescribedOperation(paths.GetProperty(AdminChangeLogSteps.AuthorsPath).GetProperty("get"), ["200", "403", "503"]);
        AssertDescribedOperation(paths.GetProperty("/v1/admin/settings").GetProperty("get"), ["200", "403", "503"]);
        var changeSetting = paths.GetProperty("/v1/admin/settings/{name}").GetProperty("put");
        AssertDescribedOperation(changeSetting, ["200", "400", "403", "404", "409", "410", "503"]);
        Assert.True(changeSetting.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _));
        AssertDescribedOperation(paths.GetProperty("/v1/admin/settings/{name}/changes").GetProperty("get"), ["200", "403", "404", "503"]);
        var usage = paths.GetProperty("/v1/admin/ai/usage").GetProperty("get");
        AssertDescribedOperation(usage, ["200", "400", "403", "503"]);
        Assert.Equal(
            [("from", "query", "date", false), ("to", "query", "date", false)],
            usage
                .GetProperty("parameters")
                .EnumerateArray()
                .Select(parameter =>
                    (
                        parameter.GetProperty("name").GetString(),
                        parameter.GetProperty("in").GetString(),
                        parameter.GetProperty("schema").GetProperty("format").GetString(),
                        parameter.TryGetProperty("required", out var isRequired) && isRequired.GetBoolean()
                    )
                )
        );
        var prices = paths.GetProperty("/v1/admin/ai/prices");
        AssertDescribedOperation(prices.GetProperty("get"), ["200", "403", "503"]);
        var addPrice = prices.GetProperty("post");
        AssertDescribedOperation(addPrice, ["200", "400", "403", "409", "410", "503"]);
        var price = paths.GetProperty("/v1/admin/ai/prices/{priceId}");
        var changePrice = price.GetProperty("put");
        AssertDescribedOperation(changePrice, ["200", "400", "403", "404", "409", "410", "503"]);
        var deletePrice = price.GetProperty("delete");
        AssertDescribedOperation(deletePrice, ["204", "400", "403", "404", "409", "410", "503"]);
        Assert.All(
            [addPrice, changePrice, deletePrice],
            operation => Assert.True(operation.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _))
        );
        var keys = paths.GetProperty("/v1/admin/ai/keys");
        AssertDescribedOperation(keys.GetProperty("get"), ["200", "403", "503"]);
        var addKey = keys.GetProperty("post");
        AssertDescribedOperation(addKey, ["200", "400", "403", "409", "410", "502", "503"]);
        var moveKey = paths.GetProperty("/v1/admin/ai/keys/{keyId}/position").GetProperty("put");
        AssertDescribedOperation(moveKey, ["204", "400", "403", "409", "410", "503"]);
        var removeKey = paths.GetProperty("/v1/admin/ai/keys/{keyId}").GetProperty("delete");
        AssertDescribedOperation(removeKey, ["204", "400", "403", "409", "410", "503"]);
        Assert.All(
            [addKey, moveKey, removeKey],
            operation => Assert.True(operation.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _))
        );
        AssertDescribedOperation(paths.GetProperty("/v1/admin/ai/models").GetProperty("get"), ["200", "403", "503"]);
        var changeModel = paths.GetProperty("/v1/admin/ai/models/{actionKind}").GetProperty("put");
        AssertDescribedOperation(changeModel, ["200", "400", "403", "404", "409", "410", "502", "503"]);
        Assert.True(changeModel.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _));
        AssertDescribedOperation(paths.GetProperty(AiPauseSteps.PausePath).GetProperty("get"), ["200", "403", "503"]);
        var changePause = paths.GetProperty(AiPauseSteps.ChangesPath).GetProperty("post");
        AssertDescribedOperation(changePause, ["200", "400", "403", "409", "410", "503"]);
        Assert.True(changePause.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _));
        AssertDescribedOperation(paths.GetProperty(AppVersionSteps.MinimumsPath).GetProperty("get"), ["200", "403", "503"]);
        var changeMinimumVersion = paths.GetProperty($"{AppVersionSteps.MinimumsPath}/{{platform}}").GetProperty("put");
        AssertDescribedOperation(changeMinimumVersion, ["200", "400", "403", "409", "410", "503"]);
        Assert.True(changeMinimumVersion.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _));
        var searchAccounts = paths.GetProperty(AdminAccountSteps.SearchPath).GetProperty("post");
        AssertDescribedOperation(searchAccounts, ["200", "400", "403", "503"]);
        var correctCredits = paths.GetProperty(AdminAccountSteps.CorrectionsPath).GetProperty("post");
        AssertDescribedOperation(correctCredits, ["200", "400", "403", "404", "409", "410", "503"]);
        AssertTakesOperationId(correctCredits);
        AssertDescribedOperation(paths.GetProperty(AdminRoleSteps.AdminsPath).GetProperty("get"), ["200", "403", "503"]);
        var readRole = paths.GetProperty(AdminRoleSteps.RolePath).GetProperty("post");
        AssertDescribedOperation(readRole, ["200", "400", "403", "404", "410", "503"]);
        var changeRole = paths.GetProperty(AdminRoleSteps.ChangesPath).GetProperty("post");
        AssertDescribedOperation(changeRole, ["200", "400", "403", "404", "409", "410", "503"]);
        AssertDescribedOperation(paths.GetProperty(AdminLock.Ai.ListPath).GetProperty("get"), ["200", "403", "503"]);
        var readAiLock = paths.GetProperty(AdminLock.Ai.LockPath).GetProperty("post");
        AssertDescribedOperation(readAiLock, ["200", "400", "403", "404", "410", "503"]);
        var changeAiLock = paths.GetProperty(AdminLock.Ai.ChangesPath).GetProperty("post");
        AssertDescribedOperation(changeAiLock, ["200", "400", "403", "404", "409", "410", "503"]);
        AssertDescribedOperation(paths.GetProperty(AdminLock.Account.ListPath).GetProperty("get"), ["200", "403", "503"]);
        var readLock = paths.GetProperty(AdminLock.Account.LockPath).GetProperty("post");
        AssertDescribedOperation(readLock, ["200", "400", "403", "404", "410", "503"]);
        var changeLock = paths.GetProperty(AdminLock.Account.ChangesPath).GetProperty("post");
        AssertDescribedOperation(changeLock, ["200", "400", "403", "404", "409", "410", "503"]);
        var readAiUsage = paths.GetProperty(AdminAccountSteps.AiUsagePath).GetProperty("post");
        AssertDescribedOperation(readAiUsage, ["200", "400", "403", "404", "410", "503"]);
        var listBookings = paths.GetProperty(AdminAccountSteps.BookingsPath).GetProperty("post");
        AssertDescribedOperation(listBookings, ["200", "400", "403", "404", "410", "503"]);
        var readSubscriptions = paths.GetProperty(AdminAccountSteps.SubscriptionsPath).GetProperty("post");
        AssertDescribedOperation(readSubscriptions, ["200", "400", "403", "404", "410", "503"]);
        var refreshSubscriptions = paths.GetProperty(AdminAccountSteps.SubscriptionRefreshesPath).GetProperty("post");
        AssertDescribedOperation(refreshSubscriptions, ["200", "400", "403", "404", "410", "502", "503"]);
        Assert.All(
            [
                searchAccounts,
                correctCredits,
                readRole,
                changeRole,
                readAiLock,
                changeAiLock,
                readLock,
                changeLock,
                readAiUsage,
                listBookings,
                readSubscriptions,
                refreshSubscriptions,
            ],
            operation => Assert.True(operation.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _))
        );
        var schemas = document.RootElement.GetProperty("components").GetProperty("schemas");
        Assert.True(schemas.TryGetProperty("AdminAccountSearchRequest", out _));
        Assert.True(schemas.TryGetProperty("AdminAccountSearchResponse", out _));
        Assert.True(schemas.TryGetProperty("AdminAccountRequest", out _));
        Assert.True(schemas.TryGetProperty("AdminCreditCorrectionRequest", out _));
        Assert.True(schemas.TryGetProperty("AdminAccountResponse", out _));
        Assert.True(schemas.TryGetProperty("AdminAccountListResponse", out _));
        Assert.True(schemas.TryGetProperty("AdminRoleResponse", out _));
        Assert.True(schemas.TryGetProperty("AdminRoleChangeRequest", out _));
        Assert.True(schemas.TryGetProperty("AdminAiLockResponse", out _));
        Assert.True(schemas.TryGetProperty("AdminAccountLockResponse", out _));
        Assert.True(schemas.TryGetProperty("AdminLockChangeRequest", out _));
        Assert.True(schemas.TryGetProperty("AdminAccountAiUsageRequest", out _));
        Assert.True(schemas.TryGetProperty("AdminAccountAiUsageResponse", out _));
        Assert.True(schemas.TryGetProperty("AdminCreditBookingsRequest", out _));
        Assert.True(schemas.TryGetProperty("AdminCreditBookingsResponse", out _));
        Assert.True(schemas.TryGetProperty("AdminAccountSubscriptionsResponse", out _));
        Assert.True(schemas.TryGetProperty("AdminSubscriptionRefreshResponse", out _));
        Assert.True(schemas.TryGetProperty("AiModelPriceListResponse", out _));
        Assert.True(schemas.TryGetProperty("AiModelPriceAdditionRequest", out _));
        Assert.True(schemas.TryGetProperty("AiModelPriceChangeRequest", out _));
        Assert.True(schemas.TryGetProperty("AiModelPriceDeletionRequest", out _));
        Assert.True(schemas.TryGetProperty("AiKeyListResponse", out _));
        Assert.True(schemas.TryGetProperty("AiKeyAdditionRequest", out _));
        Assert.True(schemas.TryGetProperty("AiKeyMoveRequest", out _));
        Assert.True(schemas.TryGetProperty("AiKeyRemovalRequest", out _));
        Assert.True(schemas.TryGetProperty("AiModelListResponse", out _));
        Assert.True(schemas.TryGetProperty("AiModelChangeRequest", out _));
        Assert.True(schemas.TryGetProperty("AiPauseResponse", out _));
        Assert.True(schemas.TryGetProperty("AiPauseChangeRequest", out _));
        Assert.True(schemas.TryGetProperty("MinimumAppVersionListResponse", out _));
        Assert.True(schemas.TryGetProperty("MinimumAppVersionChangeRequest", out _));
        Assert.True(schemas.TryGetProperty("AdminChangeLogRequest", out _));
        Assert.True(schemas.TryGetProperty("AdminChangeLogResponse", out _));
        Assert.True(schemas.TryGetProperty("AdminSettingListResponse", out _));
        Assert.True(schemas.TryGetProperty("AdminSettingChangeRequest", out _));
        Assert.True(schemas.TryGetProperty("AdminSettingChangeListResponse", out _));
        Assert.True(schemas.TryGetProperty("AiUsageReportResponse", out _));
    }

    [Fact]
    public async Task UseApi_OpenApiEnabled_DescribesOnlyVersionedPaths()
    {
        await using var api = await ApiHost.StartAsync(connectionString, OpenApiEnabled);

        using var document = await ReadDocumentAsync(api);

        var pathNames = document.RootElement.GetProperty("paths").EnumerateObject().Select(path => path.Name).ToArray();
        Assert.NotEmpty(pathNames);
        Assert.All(pathNames, pathName => Assert.StartsWith("/v1/", pathName));
    }

    [Fact]
    public async Task UseApi_OpenApiEnabled_DescribesSyncEndpoint()
    {
        await using var api = await ApiHost.StartAsync(connectionString, OpenApiEnabled);

        using var document = await ReadDocumentAsync(api);

        var sync = document.RootElement.GetProperty("paths").GetProperty("/v1/sync").GetProperty("post");
        Assert.Contains("docs/sync.md", sync.GetProperty("description").GetString());
        Assert.Contains(
            sync.GetProperty("parameters").EnumerateArray(),
            parameter => parameter.GetProperty("in").GetString() == "header" && parameter.GetProperty("name").GetString() == "Murmli-Device-Id"
        );
        Assert.True(sync.GetProperty("requestBody").GetProperty("content").TryGetProperty("application/json", out _));
        Assert.Equal(
            new[] { "200", "400", "410", "413", "415", "429", "503" },
            sync.GetProperty("responses").EnumerateObject().Select(response => response.Name).Order(StringComparer.Ordinal)
        );
        var schemas = document.RootElement.GetProperty("components").GetProperty("schemas");
        Assert.True(schemas.TryGetProperty("SyncRequest", out _));
        Assert.True(schemas.TryGetProperty("SyncResponse", out _));
    }

    [Fact]
    public async Task UseApi_OpenApiEnabled_DescribesLiveEndpoint()
    {
        await using var api = await ApiHost.StartAsync(connectionString, OpenApiEnabled);

        using var document = await ReadDocumentAsync(api);

        var live = document.RootElement.GetProperty("paths").GetProperty("/v1/sync/live").GetProperty("get");
        Assert.Contains("docs/sync.md", live.GetProperty("description").GetString());
        Assert.Contains(
            live.GetProperty("parameters").EnumerateArray(),
            parameter => parameter.GetProperty("in").GetString() == "header" && parameter.GetProperty("name").GetString() == "Murmli-Device-Id"
        );
        Assert.Equal(
            new[] { "200", "400", "410", "429" },
            live.GetProperty("responses").EnumerateObject().Select(response => response.Name).Order(StringComparer.Ordinal)
        );
        Assert.True(live.GetProperty("responses").GetProperty("200").GetProperty("content").TryGetProperty("text/event-stream", out _));
    }

    [Fact]
    public async Task UseApi_OpenApiEnabled_DescribesNumbersWithoutStrings()
    {
        await using var api = await ApiHost.StartAsync(connectionString, OpenApiEnabled);

        using var document = await ReadDocumentAsync(api);

        var serverTime = document
            .RootElement.GetProperty("components")
            .GetProperty("schemas")
            .GetProperty("SyncResponse")
            .GetProperty("properties")
            .GetProperty("serverTime");
        Assert.Equal("integer", serverTime.GetProperty("type").ToString());
        Assert.False(serverTime.TryGetProperty("pattern", out _));
    }

    [Theory]
    [InlineData("GET")]
    [InlineData("DELETE")]
    public async Task UseApi_UnversionedUserPath_ReturnsNotFound(string method)
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        using var response = await SendWithTokenAsync(api, new HttpMethod(method), "/users/me");

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    [Fact]
    public async Task UseApi_OpenApiDisabledWithToken_ReturnsNotFound()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        using var response = await SendWithTokenAsync(api, HttpMethod.Get, DocumentPath);

        Assert.Equal(HttpStatusCode.NotFound, response.StatusCode);
    }

    [Fact]
    public async Task UseApi_OpenApiDisabledWithoutToken_ReturnsUnauthorized()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        using var response = await api.HttpClient.GetAsync(DocumentPath, TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
    }

    [Fact]
    public async Task UseApi_UnhandledException_ReturnsProblemDetails()
    {
        await using var api = await ApiHost.StartAsync(connectionString, mapFailingEndpoint: true);

        using var response = await SendWithTokenAsync(api, HttpMethod.Get, ApiHost.FailingEndpointPath);

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        Assert.Equal("application/problem+json", response.Content.Headers.ContentType?.MediaType);
        var problem = await response.Content.ReadFromJsonAsync<ProblemDetails>(TestContext.Current.CancellationToken);
        Assert.Equal(StatusCodes.Status500InternalServerError, Assert.IsType<ProblemDetails>(problem).Status);
    }

    [Fact]
    public async Task UseApi_PreflightFromAdminArea_IsReleasedWithoutCredentials()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        using var response = await SendPreflightAsync(api, ApiHost.AdminOrigin);

        Assert.Equal(HttpStatusCode.NoContent, response.StatusCode);
        Assert.Equal([ApiHost.AdminOrigin], response.Headers.GetValues(AllowedOriginHeader));
        Assert.Equal(["DELETE"], response.Headers.GetValues("Access-Control-Allow-Methods"));
        Assert.Equal(["authorization,murmli-operation-id,x-custom"], response.Headers.GetValues("Access-Control-Allow-Headers"));
        Assert.False(response.Headers.Contains("Access-Control-Allow-Credentials"));
    }

    [Fact]
    public async Task UseApi_PreflightFromForeignOrigin_IsNotReleased()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        using var response = await SendPreflightAsync(api, ForeignOrigin);

        Assert.False(response.Headers.Contains(AllowedOriginHeader));
    }

    [Fact]
    public async Task UseApi_GetFromForeignOrigin_IsNotReleased()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        using var response = await SendWithTokenAsync(api, HttpMethod.Get, ProtectedPath, ForeignOrigin);

        Assert.False(response.Headers.Contains(AllowedOriginHeader));
    }

    [Fact]
    public async Task UseApi_WithoutTokenFromAdminArea_ReleasesUnauthorized()
    {
        await using var api = await ApiHost.StartAsync(connectionString);
        using var request = new HttpRequestMessage(HttpMethod.Get, ProtectedPath);
        request.Headers.Add("Origin", ApiHost.AdminOrigin);

        using var response = await api.HttpClient.SendAsync(request, TestContext.Current.CancellationToken);

        Assert.Equal(HttpStatusCode.Unauthorized, response.StatusCode);
        Assert.Equal([ApiHost.AdminOrigin], response.Headers.GetValues(AllowedOriginHeader));
    }

    [Fact]
    public async Task UseApi_WithoutAdminAccessFromAdminArea_ReleasesForbidden()
    {
        await using var api = await ApiHost.StartAsync(connectionString);

        using var response = await SendWithTokenAsync(api, HttpMethod.Get, AdminAccessPath, ApiHost.AdminOrigin);

        Assert.Equal(HttpStatusCode.Forbidden, response.StatusCode);
        Assert.Equal([ApiHost.AdminOrigin], response.Headers.GetValues(AllowedOriginHeader));
    }

    [Fact]
    public async Task UseApi_UnhandledExceptionFromAdminArea_ReleasesInternalServerError()
    {
        await using var api = await ApiHost.StartAsync(connectionString, mapFailingEndpoint: true);

        using var response = await SendWithTokenAsync(api, HttpMethod.Get, ApiHost.FailingEndpointPath, ApiHost.AdminOrigin);

        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        Assert.Equal([ApiHost.AdminOrigin], response.Headers.GetValues(AllowedOriginHeader));
    }

    private static void AssertDescribedOperation(JsonElement operation, string[] expectedResponses)
    {
        Assert.Contains("docs/api.md", operation.GetProperty("description").GetString());
        Assert.Equal(expectedResponses, ReadResponses(operation));
    }

    private static void AssertTakesOperationId(params JsonElement[] operations) =>
        Assert.All(
            operations,
            operation =>
                Assert.Contains(
                    operation.GetProperty("parameters").EnumerateArray(),
                    parameter =>
                        parameter.GetProperty("in").GetString() == "header" && parameter.GetProperty("name").GetString() == "Murmli-Operation-Id"
                )
        );

    private static IEnumerable<string> ReadResponses(JsonElement operation) =>
        operation.GetProperty("responses").EnumerateObject().Select(response => response.Name).Order(StringComparer.Ordinal);

    private static async Task<JsonDocument> ReadDocumentAsync(ApiHost api)
    {
        using var response = await api.HttpClient.GetAsync(DocumentPath, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        await using var content = await response.Content.ReadAsStreamAsync(TestContext.Current.CancellationToken);
        return await JsonDocument.ParseAsync(content, cancellationToken: TestContext.Current.CancellationToken);
    }

    private static async Task<HttpResponseMessage> SendPreflightAsync(ApiHost api, string origin)
    {
        using var request = new HttpRequestMessage(HttpMethod.Options, ProtectedPath);
        request.Headers.Add("Origin", origin);
        request.Headers.Add("Access-Control-Request-Method", "DELETE");
        request.Headers.Add("Access-Control-Request-Headers", "authorization,murmli-operation-id,x-custom");
        return await api.HttpClient.SendAsync(request, TestContext.Current.CancellationToken);
    }

    private static async Task<HttpResponseMessage> SendWithTokenAsync(ApiHost api, HttpMethod method, string path, string? origin = null)
    {
        using var request = new HttpRequestMessage(method, path);
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", TestTokens.Create("100000000000000001"));
        if (origin is not null)
        {
            request.Headers.Add("Origin", origin);
        }

        return await api.HttpClient.SendAsync(request, TestContext.Current.CancellationToken);
    }
}
