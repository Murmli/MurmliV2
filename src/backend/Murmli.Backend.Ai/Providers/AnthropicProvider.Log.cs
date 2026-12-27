using Anthropic.Models.Messages;
using Microsoft.Extensions.Logging;
using Murmli.Backend.Ai.Diagnostics;

namespace Murmli.Backend.Ai.Providers;

internal sealed partial class AnthropicProvider
{
    [LoggerMessage(
        EventId = LogEvents.AiKeySkipped,
        EventName = nameof(LogEvents.AiKeySkipped),
        Level = LogLevel.Warning,
        Message = "The AI key number {"
            + LogProperties.KeyNumber
            + "} is skipped for a while after the status code {"
            + LogProperties.StatusCode
            + "}, request {"
            + LogProperties.RequestId
            + "}"
    )]
    private partial void LogKeySkipped(int keyNumber, int statusCode, string? requestId);

    [LoggerMessage(
        EventId = LogEvents.AiKeysUnavailable,
        EventName = nameof(LogEvents.AiKeysUnavailable),
        Level = LogLevel.Error,
        Message = "None of the {" + LogProperties.KeyCount + "} AI keys is usable"
    )]
    private partial void LogKeysUnavailable(int keyCount);

    [LoggerMessage(
        EventId = LogEvents.AiCallRejected,
        EventName = nameof(LogEvents.AiCallRejected),
        Level = LogLevel.Warning,
        Message = "The AI provider rejected the call with the status code {"
            + LogProperties.StatusCode
            + "}, type {"
            + LogProperties.ErrorType
            + "}, code {"
            + LogProperties.ErrorCode
            + "}, request {"
            + LogProperties.RequestId
            + "}"
    )]
    private partial void LogCallRejected(int statusCode, string? errorType, string? errorCode, string? requestId);

    [LoggerMessage(
        EventId = LogEvents.AiCallFailed,
        EventName = nameof(LogEvents.AiCallFailed),
        Level = LogLevel.Warning,
        Message = "The AI call ended without a readable answer: {" + LogProperties.ExceptionType + "}"
    )]
    private partial void LogCallFailed(string exceptionType);

    [LoggerMessage(
        EventId = LogEvents.AiAnswerUnusable,
        EventName = nameof(LogEvents.AiAnswerUnusable),
        Level = LogLevel.Information,
        Message = "The AI answer is unusable, stop reason {" + LogProperties.StopReason + "}"
    )]
    private partial void LogAnswerUnusable(StopReason? stopReason);

    [LoggerMessage(
        EventId = LogEvents.AiModelMissing,
        EventName = nameof(LogEvents.AiModelMissing),
        Level = LogLevel.Error,
        Message = "The action has no AI model"
    )]
    private partial void LogModelMissing();
}
