using System.IO.Compression;
using System.Net;
using System.Net.Http.Headers;
using System.Net.Http.Json;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;
using Murmli.Backend.Api.Tests.Infrastructure.TestDataTypes;
using Murmli.Backend.Api.Users;
using Murmli.Backend.Data.Sync;
using Murmli.Backend.Sync.Protocol;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class SyncTestDevice
{
    private const string DeviceIdHeader = "Murmli-Device-Id";

    private const string ResponseContentType = "application/json; charset=utf-8";

    public const string ShoppingListDataType = "shoppingList";

    public const string ShoppingListItemDataType = "shoppingListItem";

    public const string ShoppingListScopeKind = "shoppingList";

    public const string AccountProfileDataType = "accountProfile";

    public const string AccountStatusDataType = "accountStatus";

    public static readonly string[] AllDataTypes = [TestNoteType.DataTypeName, TestBoardType.DataTypeName, TestCardType.DataTypeName];

    public static readonly string[] ShoppingDataTypes = [ShoppingListDataType, ShoppingListItemDataType];

    private static readonly JsonSerializerOptions ResponseSerializerOptions = new(JsonSerializerOptions.Strict)
    {
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
    };

    private readonly ApiHost api;

    private readonly List<string> responseBodies = [];

    private Guid? personalScopeId;

    private SyncTestDevice(ApiHost api, string authUserId, Guid accountId, string displayName, Guid? personalScopeId)
    {
        this.api = api;
        AuthUserId = authUserId;
        AccountId = accountId;
        DisplayName = displayName;
        this.personalScopeId = personalScopeId;
    }

    public string AuthUserId { get; }

    public Guid AccountId { get; }

    public string DisplayName { get; }

    public Guid DeviceId { get; } = Guid.NewGuid();

    public string? Token { get; set; }

    public IReadOnlyList<string> ResponseBodies => responseBodies;

    public Guid PersonalScopeId =>
        personalScopeId ?? throw new InvalidOperationException("The device learns its personal scope only from a sync response.");

    public static string CreateAuthUserId() => $"sync-{Guid.NewGuid():N}";

    public static async Task<SyncTestDevice> SignInAsync(ApiHost api, string? authUserId = null, bool firstSync = true)
    {
        var subject = authUserId ?? CreateAuthUserId();
        var user = await api.GetUserAsync(subject);
        var device = new SyncTestDevice(api, subject, user.Id, user.DisplayName, personalScopeId: null);
        if (firstSync)
        {
            await device.SyncAsync();
        }

        return device;
    }

    public static SyncTestDevice WithoutAccount(ApiHost api) => new(api, CreateAuthUserId(), Guid.Empty, displayName: "", personalScopeId: null);

    public static async Task<SyncResponse> ReadResponseAsync(HttpResponseMessage response, bool compressed = false) =>
        DeserializeResponse(await ReadBodyAsync(response, compressed));

    public static async Task<string> ReadBodyAsync(HttpResponseMessage response, bool compressed)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var bytes = await response.Content.ReadAsByteArrayAsync(cancellationToken);
        var contentType = response.Content.Headers.ContentType?.ToString();
        Assert.True(
            response.StatusCode == HttpStatusCode.OK && contentType == ResponseContentType,
            $"The sync answered {(int)response.StatusCode} with the Content-Type {contentType}: {Encoding.UTF8.GetString(bytes)}"
        );
        Assert.Contains("Accept-Encoding", response.Headers.Vary);
        if (!compressed)
        {
            Assert.Empty(response.Content.Headers.ContentEncoding);
            return Encoding.UTF8.GetString(bytes);
        }

        Assert.Equal(new[] { "gzip" }, response.Content.Headers.ContentEncoding);
        await using var decompression = new GZipStream(new MemoryStream(bytes), CompressionMode.Decompress);
        using var reader = new StreamReader(decompression, Encoding.UTF8);
        return await reader.ReadToEndAsync(cancellationToken);
    }

    public static SyncResponse DeserializeResponse(string body) =>
        Assert.IsType<SyncResponse>(JsonSerializer.Deserialize<SyncResponse>(body, ResponseSerializerOptions));

    public static async Task<JsonElement> AssertProblemAsync(HttpResponseMessage response, HttpStatusCode statusCode, string problemType)
    {
        Assert.Equal(statusCode, response.StatusCode);
        Assert.Equal("application/problem+json", response.Content.Headers.ContentType?.MediaType);
        var problem = await response.Content.ReadFromJsonAsync<JsonElement>(TestContext.Current.CancellationToken);
        Assert.Equal(problemType, problem.GetProperty("type").GetString());
        return problem;
    }

    public static JsonObject ItemFields(string name, string category = "dairy", string language = "de") =>
        new() { ["name"] = name, ["category"] = category, ["language"] = language };

    public SyncTestDevice OtherDevice(ApiHost? otherApi = null) => new(otherApi ?? api, AuthUserId, AccountId, DisplayName, personalScopeId);

    public Task<SyncResponse> SyncAsync(params JsonObject[] commands) => SyncAsync([TestNoteType.DataTypeName], commands);

    public Task<SyncResponse> SyncAllAsync(params JsonObject[] commands) => SyncAsync(AllDataTypes, commands);

    public Task<SyncResponse> SyncShoppingAsync(params JsonObject[] commands) => SyncAsync(ShoppingDataTypes, commands);

    public async Task<SyncResponse> SyncAsync(IReadOnlyList<string> dataTypes, IReadOnlyList<JsonObject> commands)
    {
        using var response = await SendAsync(JsonContent.Create(CreateBody(dataTypes, commands)), DeviceId.ToString());
        return await ReadAsync(response);
    }

    public async Task ApplyAllAsync(params JsonObject[] commands)
    {
        var response = await SyncAllAsync(commands);
        Assert.Equal(commands.Select(command => new SyncCommandResult(SyncTestCommands.GetId(command), "applied")), response.Results);
    }

    public async Task ApplyOnOtherDeviceAsync(params JsonObject[] commands)
    {
        var response = await OtherDevice().SyncAsync(commands);
        Assert.All(response.Results, result => Assert.Equal("applied", result.Status));
    }

    public async Task<SyncResponse> SyncRawAsync(string commandsJson)
    {
        var body = $$"""{"token":{{JsonSerializer.Serialize(Token)}},"dataTypes":["{{TestNoteType.DataTypeName}}"],"commands":{{commandsJson}}}""";
        using var response = await SendAsync(new StringContent(body, Encoding.UTF8, "application/json"), DeviceId.ToString());
        return await ReadAsync(response);
    }

    public async Task<HttpResponseMessage> SendAsync(
        HttpContent? content,
        string? deviceIdHeader,
        string? traceParent = null,
        string? acceptEncoding = null
    )
    {
        using var request = new HttpRequestMessage(HttpMethod.Post, "/v1/sync") { Content = content };
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", TestTokens.Create(AuthUserId));
        if (deviceIdHeader is not null)
        {
            request.Headers.TryAddWithoutValidation(DeviceIdHeader, deviceIdHeader);
        }

        if (traceParent is not null)
        {
            request.Headers.Add("traceparent", traceParent);
        }

        if (acceptEncoding is not null)
        {
            request.Headers.TryAddWithoutValidation("Accept-Encoding", acceptEncoding);
        }

        return await api.HttpClient.SendAsync(request, TestContext.Current.CancellationToken);
    }

    public Task<LiveStream> OpenLiveAsync(bool ownHttpClient = false, string? acceptEncoding = null) =>
        LiveStream.OpenAsync(api.HttpClient, AuthUserId, DeviceId, ownHttpClient, acceptEncoding);

    public Task<HttpResponseMessage> SendLiveAsync(string? deviceIdHeader) =>
        LiveStream.SendAsync(api.HttpClient, TestTokens.Create(AuthUserId), deviceIdHeader);

    public async Task<HttpResponseMessage> SendAuthorizedAsync(HttpMethod method, string path)
    {
        using var request = new HttpRequestMessage(method, path);
        return await SendAuthorizedAsync(request);
    }

    public async Task<HttpResponseMessage> SendAuthorizedAsync(HttpRequestMessage request)
    {
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", TestTokens.Create(AuthUserId));
        return await api.HttpClient.SendAsync(request, TestContext.Current.CancellationToken);
    }

    public Task<HttpResponseMessage> SetDisplayNameAsync(string displayName) =>
        PutDisplayNameAsync(JsonContent.Create(new DisplayNameRequest(displayName)));

    public async Task<HttpResponseMessage> PutDisplayNameAsync(HttpContent? content)
    {
        using var request = new HttpRequestMessage(HttpMethod.Put, "/v1/users/me/display-name") { Content = content };
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", TestTokens.Create(AuthUserId));
        return await api.HttpClient.SendAsync(request, TestContext.Current.CancellationToken);
    }

    public JsonObject CreateBody(params JsonObject[] commands) => CreateBody([TestNoteType.DataTypeName], commands);

    public JsonObject CreateBody(IReadOnlyList<string> dataTypes, IReadOnlyList<JsonObject> commands) =>
        SyncTestCommands.CreateBody(Token, dataTypes, commands);

    public JsonObject CreateNote(
        Guid noteId,
        DateTimeOffset time,
        string title,
        string? color = null,
        decimal? weight = null,
        Guid? scopeId = null
    )
    {
        var fields = new JsonObject { ["title"] = title };
        if (color is not null || weight is not null)
        {
            fields["color"] = color;
            fields["weight"] = weight;
        }

        return CreateCommand("create", TestNoteType.DataTypeName, scopeId ?? PersonalScopeId, noteId, time, fields);
    }

    public JsonObject SetNoteFields(Guid noteId, DateTimeOffset time, JsonObject fields, Guid? scopeId = null) =>
        CreateCommand("setFields", TestNoteType.DataTypeName, scopeId ?? PersonalScopeId, noteId, time, fields.DeepClone().AsObject());

    public JsonObject DeleteNote(Guid noteId, DateTimeOffset time, Guid? scopeId = null) =>
        CreateCommand("delete", TestNoteType.DataTypeName, scopeId ?? PersonalScopeId, noteId, time, fields: null);

    public JsonObject CreateBoard(Guid boardId, DateTimeOffset time, string title) =>
        CreateCommand("create", TestBoardType.DataTypeName, boardId, boardId, time, new JsonObject { ["title"] = title });

    public JsonObject SetBoardTitle(Guid boardId, DateTimeOffset time, string title) =>
        CreateCommand("setFields", TestBoardType.DataTypeName, boardId, boardId, time, new JsonObject { ["title"] = title });

    public JsonObject DeleteBoard(Guid boardId, DateTimeOffset time) =>
        CreateCommand("delete", TestBoardType.DataTypeName, boardId, boardId, time, fields: null);

    public JsonObject CreateCard(Guid boardId, Guid cardId, DateTimeOffset time, string text) =>
        CreateCommand("create", TestCardType.DataTypeName, boardId, cardId, time, new JsonObject { ["text"] = text });

    public JsonObject SetCardFields(Guid boardId, Guid cardId, DateTimeOffset time, JsonObject fields) =>
        CreateCommand("setFields", TestCardType.DataTypeName, boardId, cardId, time, fields.DeepClone().AsObject());

    public JsonObject DeleteCard(Guid boardId, Guid cardId, DateTimeOffset time) =>
        CreateCommand("delete", TestCardType.DataTypeName, boardId, cardId, time, fields: null);

    public JsonObject CreateList(Guid listId, DateTimeOffset time, string name) =>
        CreateCommand("create", ShoppingListDataType, listId, listId, time, new JsonObject { ["name"] = name });

    public JsonObject DeleteList(Guid listId, DateTimeOffset time) =>
        CreateCommand("delete", ShoppingListDataType, listId, listId, time, fields: null);

    public JsonObject CreateItem(Guid listId, Guid itemId, DateTimeOffset time, JsonObject fields) =>
        CreateCommand("create", ShoppingListItemDataType, listId, itemId, time, fields.DeepClone().AsObject());

    public JsonObject SetItemFields(Guid listId, Guid itemId, DateTimeOffset time, JsonObject fields) =>
        CreateCommand("setFields", ShoppingListItemDataType, listId, itemId, time, fields.DeepClone().AsObject());

    public JsonObject DeleteItem(Guid listId, Guid itemId, DateTimeOffset time) =>
        CreateCommand("delete", ShoppingListItemDataType, listId, itemId, time, fields: null);

    public JsonObject CreateCommand(string kind, string dataType, Guid scopeId, Guid recordId, DateTimeOffset time, JsonObject? fields) =>
        SyncTestCommands.Create(kind, dataType, scopeId, recordId, time, fields);

    private async Task<SyncResponse> ReadAsync(HttpResponseMessage response)
    {
        var body = await ReadBodyAsync(response, compressed: false);
        responseBodies.Add(body);
        var syncResponse = DeserializeResponse(body);
        Token = syncResponse.Token;
        personalScopeId ??= syncResponse.Scopes.FirstOrDefault(scope => scope.Kind == SyncScope.PersonalKind)?.ScopeId;
        return syncResponse;
    }
}
