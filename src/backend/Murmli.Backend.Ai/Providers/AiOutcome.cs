namespace Murmli.Backend.Ai.Providers;

// Classes instead of records: the generated ToString of a record would print the answer
internal abstract class AiOutcome
{
    private AiOutcome() { }

    public TokenUsage? Usage { get; init; }

    public sealed class Answered(string text) : AiOutcome
    {
        public string Text { get; } = text;
    }

    public sealed class Unusable : AiOutcome;

    public sealed class TechnicalFailure : AiOutcome;
}
