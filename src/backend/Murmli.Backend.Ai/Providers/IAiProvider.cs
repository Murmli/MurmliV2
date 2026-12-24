namespace Murmli.Backend.Ai.Providers;

internal interface IAiProvider
{
    Task<AiOutcome> CompleteAsync(AiRequest request, CancellationToken cancellationToken = default);
}
