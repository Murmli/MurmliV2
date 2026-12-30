using System.Collections.Concurrent;
using System.Net;
using System.Text;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class AuthServiceHttpMessageHandler : HttpMessageHandler
{
    private readonly ConcurrentQueue<AuthServiceRequest> requests = new();

    public HttpStatusCode ResponseStatusCode { get; set; } = HttpStatusCode.NoContent;

    public string? AppleNotificationResponseJson { get; set; }

    public Exception? TransportFailure { get; set; }

    public string? FailingAuthUserId { get; set; }

    public IReadOnlyCollection<AuthServiceRequest> Requests => requests;

    protected override async Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        var body = request.Content is null ? null : await request.Content.ReadAsStringAsync(cancellationToken);
        requests.Enqueue(
            new AuthServiceRequest(request.Method, request.RequestUri!.AbsolutePath, request.Headers.Authorization?.ToString(), body)
        );
        if (TransportFailure is not null)
        {
            throw TransportFailure;
        }

        if (FailingAuthUserId is not null && body is not null && body.Contains(FailingAuthUserId, StringComparison.Ordinal))
        {
            return new HttpResponseMessage(HttpStatusCode.ServiceUnavailable);
        }

        if (AppleNotificationResponseJson is not null && request.RequestUri.AbsolutePath == "/service/apple-notification")
        {
            return new HttpResponseMessage(HttpStatusCode.OK)
            {
                Content = new StringContent(AppleNotificationResponseJson, Encoding.UTF8, "application/json"),
            };
        }

        return new HttpResponseMessage(ResponseStatusCode);
    }
}
