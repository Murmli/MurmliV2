namespace Murmli.Backend.Api.Tests.Infrastructure.SyncLoad;

internal sealed class SyncLoadApiAddressHandler(Func<Uri> readApiAddress) : DelegatingHandler(new SocketsHttpHandler { UseProxy = false })
{
    protected override Task<HttpResponseMessage> SendAsync(HttpRequestMessage request, CancellationToken cancellationToken)
    {
        request.RequestUri = new Uri(readApiAddress(), request.RequestUri?.PathAndQuery);
        return base.SendAsync(request, cancellationToken);
    }
}
