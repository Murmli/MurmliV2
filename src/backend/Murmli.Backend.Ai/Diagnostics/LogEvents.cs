namespace Murmli.Backend.Ai.Diagnostics;

internal static class LogEvents
{
    public const int ItemRefinementAttemptFailed = 5000;

    public const int ItemRefinementAttemptThrew = 5001;

    public const int ItemRefinementCompleted = 5002;

    public const int RefinedArticleNotWritten = 5003;

    public const int AiKeySkipped = 5010;

    public const int AiKeysUnavailable = 5011;

    public const int AiCallRejected = 5012;

    public const int AiCallFailed = 5013;

    public const int AiAnswerUnusable = 5014;

    public const int AiKeyUnreadable = 5015;

    public const int AiModelMissing = 5016;

    public const int AiPauseChanged = 5017;
}
