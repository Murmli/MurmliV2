namespace Murmli.Backend.Ai.Providers;

// Values of the API, described in docs/api.md
internal static class AiTestReasons
{
    public const string AnswerUnusable = "answerUnusable";

    public const string Exhausted = "exhausted";

    public const string Forbidden = "forbidden";

    public const string Invalid = "invalid";

    public const string NoUsableKey = "noUsableKey";

    public const string Other = "other";

    public const string OutputTruncated = "outputTruncated";

    public const string RequestRejected = "requestRejected";

    public const string UnknownModel = "unknownModel";
}
