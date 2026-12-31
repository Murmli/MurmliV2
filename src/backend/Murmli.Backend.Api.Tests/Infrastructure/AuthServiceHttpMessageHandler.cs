using System.Collections.Concurrent;
using System.Net;
using System.Text;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class AuthServiceHttpMessageHandler : HttpMessageHandler
{
    private readonly ConcurrentQueue<AuthServiceRequest> requests = new();

    public HttpStatusCode ResponseStatusCode { get; set; } = HttpStatusCode.NoContent;

    public string? ResponseBody { get; set; }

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

        return new HttpResponseMessage(ResponseStatusCode)
        {
            Content = ResponseBody is null ? null : new StringContent(ResponseBody, Encoding.UTF8, "application/json"),
        };
    }
}
