namespace Murmli.Backend.Ai.Providers;

internal interface IAiProvider
{
    Task<AiOutcome> CompleteAsync(AiRequest request, CancellationToken cancellationToken = default);

    // Shows that the provider accepts the key, not that it has a balance
    Task<AiTestOutcome> TestKeyAsync(string apiKey, CancellationToken cancellationToken = default);

    // Costs like a real call. It counts nowhere here, neither as a usage nor in the metric
    Task<AiModelTestAnswer> TestModelAsync(AiRequest request, string model, CancellationToken cancellationToken = default);
}
