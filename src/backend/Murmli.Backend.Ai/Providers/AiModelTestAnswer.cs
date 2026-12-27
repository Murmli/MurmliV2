namespace Murmli.Backend.Ai.Providers;

// Classes instead of records: the generated ToString of a record would print the answer
internal abstract class AiModelTestAnswer
{
    private AiModelTestAnswer() { }

    public sealed class Answered(string text) : AiModelTestAnswer
    {
        public string Text { get; } = text;
    }

    // The reason is one of AiTestReasons
    public sealed class Rejected(string reason) : AiModelTestAnswer
    {
        public string Reason { get; } = reason;
    }

    public sealed class Unavailable : AiModelTestAnswer;
}
