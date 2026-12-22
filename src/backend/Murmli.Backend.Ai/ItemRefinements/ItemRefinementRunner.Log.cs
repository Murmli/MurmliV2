using Microsoft.Extensions.Logging;
using Murmli.Backend.Ai.Diagnostics;

namespace Murmli.Backend.Ai.ItemRefinements;

public sealed partial class ItemRefinementRunner
{
    [LoggerMessage(
        EventId = LogEvents.ItemRefinementAttemptFailed,
        EventName = nameof(LogEvents.ItemRefinementAttemptFailed),
        Level = LogLevel.Warning,
        Message = "Refining the item {"
            + LogProperties.RecordId
            + "} of the scope {"
            + LogProperties.ScopeId
            + "} failed, failed attempts so far: {"
            + LogProperties.FailedAttemptCount
            + "}"
    )]
    private partial void LogAttemptFailed(Guid scopeId, Guid recordId, int failedAttemptCount);

    [LoggerMessage(
        EventId = LogEvents.ItemRefinementAttemptThrew,
        EventName = nameof(LogEvents.ItemRefinementAttemptThrew),
        Level = LogLevel.Error,
        Message = "Refining the item {"
            + LogProperties.RecordId
            + "} of the scope {"
            + LogProperties.ScopeId
            + "} threw an unexpected {"
            + LogProperties.ExceptionType
            + "}"
    )]
    private partial void LogAttemptThrew(Guid scopeId, Guid recordId, string exceptionType);

    [LoggerMessage(
        EventId = LogEvents.ItemRefinementCompleted,
        EventName = nameof(LogEvents.ItemRefinementCompleted),
        Level = LogLevel.Information,
        Message = "Refining the item {"
            + LogProperties.RecordId
            + "} of the scope {"
            + LogProperties.ScopeId
            + "} ended with {"
            + LogProperties.ArticleCount
            + "} articles, first write {"
            + LogProperties.Status
            + "}"
    )]
    private partial void LogCompleted(Guid scopeId, Guid recordId, int articleCount, string status);

    [LoggerMessage(
        EventId = LogEvents.RefinedArticleNotWritten,
        EventName = nameof(LogEvents.RefinedArticleNotWritten),
        Level = LogLevel.Warning,
        Message = "An article refined from the item {"
            + LogProperties.RecordId
            + "} of the scope {"
            + LogProperties.ScopeId
            + "} was not written: {"
            + LogProperties.Status
            + "}, reason {"
            + LogProperties.Reason
            + "}"
    )]
    private partial void LogArticleNotWritten(Guid scopeId, Guid recordId, string status, string? reason);
}
