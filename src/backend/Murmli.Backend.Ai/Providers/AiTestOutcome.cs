namespace Murmli.Backend.Ai.Providers;

// The reason is one of AiTestReasons and belongs only to Rejected
internal sealed record AiTestOutcome(AiTestStatus Status, string? Reason = null);
