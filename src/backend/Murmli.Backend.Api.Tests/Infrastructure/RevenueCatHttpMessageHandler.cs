using System.Collections.Concurrent;
using System.Net;
using System.Net.Http.Json;
using System.Text.Json.Nodes;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class RevenueCatHttpMessageHandler : HttpMessageHandler
{
    public const string ProjectId = "test-project";

    private readonly ConcurrentQueue<string> requests = new();

    public ConcurrentDictionary<string, StoredCustomer> Customers { get; } = new();

    public bool FindsAliases { get; set; } = true;

    public int PageSize { get; set; } = 100;

    // Answers instead of the stored customers when it returns a response
    public Func<HttpRequestMessage, HttpResponseMessage?>? Failure { get; set; }

    public Func<HttpRequestMessage, Task>? BeforeAnswer { get; set; }

    public IReadOnlyCollection<string> Requests => requests;

    public void SetSubscriptions(Guid accountId, params JsonObject[] subscriptions) =>
        Customers[accountId.ToString()] = new StoredCustomer(accountId.ToString(), [], subscriptions);

    public void ClearRequests() => requests.Clear();

    // The next request has started once the task ends, and gets its answer once the source is completed
    public (Task Started, TaskCompletionSource Answer) HoldNextAnswer()
    {
        var started = new TaskCompletionSource();
        var answer = new TaskCompletionSource();
        BeforeAnswer = _ =>
        {
            BeforeAnswer = null;
            started.SetResult();
            return answer.Task;
        };
        return (started.Task, answer);
    }

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        var path = Uri.UnescapeDataString(request.RequestUri!.PathAndQuery);
        requests.Enqueue($"{request.Method} {path}");
        Assert.Equal($"Bearer {ApiHost.RevenueCatApiKey}", request.Headers.Authorization?.ToString());
        var answer = Failure?.Invoke(request) ?? Answer(request.Method, path);
        if (BeforeAnswer is { } beforeAnswer)
        {
            await beforeAnswer(request).WaitAsync(cancellationToken);
        }

        return answer;
    }

    private HttpResponseMessage Answer(HttpMethod method, string path)
    {
        const string prefix = "/v2/projects/" + ProjectId + "/customers";
        Assert.StartsWith(prefix, path);
        var rest = path[prefix.Length..];
        if (rest.StartsWith("?search=", StringComparison.Ordinal))
        {
            var term = rest["?search=".Length..];
            return List(
                [
                    .. Customers
                        .Values.Where(customer => customer.HasId(term))
                        .Select(customer => new JsonObject { ["object"] = "customer", ["id"] = customer.Id }),
                ],
                next: null
            );
        }

        var segments = rest.TrimStart('/').Split('/', '?');
        var found = Customers.Values.SingleOrDefault(customer => customer.Id == segments[0] || (FindsAliases && customer.HasId(segments[0])));
        if (found is null)
        {
            return new HttpResponseMessage(HttpStatusCode.NotFound)
            {
                Content = JsonContent.Create(new { type = "resource_missing", message = "SECRET-CONTENT" }),
            };
        }

        if (method == HttpMethod.Delete)
        {
            Customers.TryRemove(found.Id, out _);
            return new HttpResponseMessage(HttpStatusCode.OK) { Content = JsonContent.Create(new { @object = "customer", id = found.Id }) };
        }

        var start = rest.Contains("starting_after=", StringComparison.Ordinal) ? int.Parse(rest.Split("starting_after=")[1]) : 0;
        var page = found.Subscriptions.Skip(start).Take(PageSize).Select(subscription => subscription.DeepClone().AsObject()).ToArray();
        return List(
            page,
            start + PageSize < found.Subscriptions.Length ? $"{prefix}/{segments[0]}/subscriptions?starting_after={start + PageSize}" : null
        );
    }

    private static HttpResponseMessage List(JsonObject[] items, string? next) =>
        new(HttpStatusCode.OK)
        {
            // RevenueCat documents both a missing and an empty value for the last page
            Content = JsonContent.Create(
                next is null && items.Length % 2 == 0
                    ? new JsonObject { ["object"] = "list", ["items"] = new JsonArray([.. items]) }
                    : new JsonObject
                    {
                        ["object"] = "list",
                        ["items"] = new JsonArray([.. items]),
                        ["next_page"] = next,
                    }
            ),
        };

    internal sealed record StoredCustomer(string Id, string[] Aliases, JsonObject[] Subscriptions)
    {
        public bool HasId(string id) => Id == id || Aliases.Contains(id);
    }
}
