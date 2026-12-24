using System.Collections.Concurrent;
using System.Net;
using System.Net.Http.Json;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class AiProviderHttpMessageHandler : HttpMessageHandler
{
    private readonly ConcurrentQueue<AiProviderRequest> requests = new();

    // An outage until a test decides otherwise, so a forgotten answer never looks like a success
    public Func<AiProviderRequest, CancellationToken, Task<HttpResponseMessage>> Answer { get; set; } = (_, _) => Task.FromResult(CreateOutage());

    public IReadOnlyCollection<AiProviderRequest> Requests => requests;

    public static HttpResponseMessage CreateText(string text, string stopReason = "end_turn", string model = ApiHost.AiProviderModel) =>
        new(HttpStatusCode.OK)
        {
            Content = JsonContent.Create(
                new
                {
                    id = "msg_test",
                    type = "message",
                    role = "assistant",
                    model,
                    content = new[] { new { type = "text", text } },
                    stop_reason = stopReason,
                    stop_sequence = (string?)null,
                    usage = new { input_tokens = 3, output_tokens = 2 },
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

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        var aiProviderRequest = new AiProviderRequest(
            request.Headers.Authorization!.Parameter!,
            await request.Content!.ReadAsStringAsync(cancellationToken)
        );
        requests.Enqueue(aiProviderRequest);
        return await Answer(aiProviderRequest, cancellationToken);
    }
}
