namespace Murmli.Backend.Api.Tests.Infrastructure;

// The body is empty for a request without one
internal sealed record AiProviderRequest(string ApiKey, HttpMethod Method, string Path, string Body);
