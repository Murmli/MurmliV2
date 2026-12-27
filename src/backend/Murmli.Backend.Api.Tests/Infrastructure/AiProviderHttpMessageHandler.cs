using System.Collections.Concurrent;
using System.Net;
using System.Net.Http.Json;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class AiProviderHttpMessageHandler : HttpMessageHandler
{
    private const string ModelsPath = "/v1/models";

    private readonly ConcurrentQueue<AiProviderRequest> requests = new();

    // An outage until a test decides otherwise, so a forgotten answer never looks like a success
    public Func<AiProviderRequest, CancellationToken, Task<HttpResponseMessage>> Answer { get; set; } = (_, _) => Task.FromResult(CreateOutage());

    // Separate, so that the test of a new key never uses up or changes an answer meant for a refinement
    public Func<AiProviderRequest, CancellationToken, Task<HttpResponseMessage>> KeyTestAnswer { get; set; } =
        (_, _) => Task.FromResult(CreateOutage());

    public IReadOnlyCollection<AiProviderRequest> Requests => requests;

    // Without a text the content is empty
    public static HttpResponseMessage CreateText(string? text, string stopReason = "end_turn", string model = ApiHost.AiProviderModel) =>
        new(HttpStatusCode.OK)
        {
            Content = JsonContent.Create(
                new
                {
                    id = "msg_test",
                    type = "message",
                    role = "assistant",
                    model,
                    content = text is null ? [] : new[] { new { type = "text", text } },
                    stop_reason = stopReason,
                    stop_sequence = (string?)null,
                    usage = new { input_tokens = 3, output_tokens = 2 },
                }
            ),
        };

    public static HttpResponseMessage CreateModelList() =>
        new(HttpStatusCode.OK)
        {
            Content = JsonContent.Create(
                new
                {
                    data = new[]
                    {
                        new
                        {
                            id = ApiHost.AiProviderModel,
                            type = "model",
                            display_name = "Test Model",
                            created_at = "2026-01-01T00:00:00Z",
                        },
                    },
                    has_more = false,
                    first_id = ApiHost.AiProviderModel,
                    last_id = ApiHost.AiProviderModel,
                }
            ),
        };

    public static HttpResponseMessage CreateError(int statusCode, string type, string message = "The AI provider failed on purpose.", string? errorCode = null) =>
        new((HttpStatusCode)statusCode)
        {
            Content = JsonContent.Create(
                new
                {
                    type = "error",
                    error = new { type, message, details = new { error_code = errorCode } },
                    request_id = "req_test",
                }
            ),
        };

    public static HttpResponseMessage CreateOutage() => CreateError(529, "overloaded_error");

    public void AnswerWithText(string text) => Answer = (_, _) => Task.FromResult(CreateText(text));

    public void AnswerWithOutage() => Answer = (_, _) => Task.FromResult(CreateOutage());

    public HeldAiAnswer HoldAnswer()
    {
        var heldAnswer = new HeldAiAnswer();
        Answer = (_, cancellationToken) => heldAnswer.AnswerAsync(cancellationToken);
        return heldAnswer;
    }

    public void AcceptKeys() => KeyTestAnswer = (_, _) => Task.FromResult(CreateModelList());

    public HeldAiAnswer HoldKeyTest()
    {
        var heldAnswer = new HeldAiAnswer();
        KeyTestAnswer = (_, cancellationToken) => heldAnswer.AnswerAsync(cancellationToken);
        return heldAnswer;
    }

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        var aiProviderRequest = new AiProviderRequest(
            request.Headers.Authorization!.Parameter!,
            request.Method,
            request.RequestUri!.AbsolutePath,
            request.Content is null ? "" : await request.Content.ReadAsStringAsync(cancellationToken)
        );
        requests.Enqueue(aiProviderRequest);
        return await (aiProviderRequest.Path == ModelsPath ? KeyTestAnswer : Answer)(aiProviderRequest, cancellationToken);
    }
}
