using System.Diagnostics.Metrics;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Ai.Diagnostics;

internal sealed class AiTelemetry(IMeterFactory meterFactory)
{
    private readonly Histogram<long> tokens = meterFactory.Create("Murmli.Backend.Ai").CreateHistogram<long>("murmli.ai.tokens", "{token}");

    public void RecordAnswer(CreditActionKind actionKind, bool isUsable, long inputTokens, long outputTokens)
    {
        Record("input", inputTokens);
        Record("output", outputTokens);

        void Record(string tokenType, long count) =>
            tokens.Record(
                count,
                new("murmli.ai.action.kind", actionKind.Key),
                new("murmli.ai.answer.outcome", isUsable ? "answered" : "unusable"),
                new("murmli.ai.token.type", tokenType)
            );
    }
}
