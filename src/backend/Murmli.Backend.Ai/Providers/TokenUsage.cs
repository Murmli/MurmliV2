namespace Murmli.Backend.Ai.Providers;

internal sealed record TokenUsage(string Model, long InputTokens, long OutputTokens);
