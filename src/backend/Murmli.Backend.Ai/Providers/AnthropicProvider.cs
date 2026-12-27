using System.Collections.Concurrent;
using System.Net;
using System.Text.Json;
using Anthropic;
using Anthropic.Core;
using Anthropic.Core.Telemetry;
using Anthropic.Exceptions;
using Anthropic.Models;
using Anthropic.Models.Messages;
using Anthropic.Models.Models;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Ai.Diagnostics;
using Murmli.Backend.Ai.Settings;
using Murmli.Backend.Data.Ai;

namespace Murmli.Backend.Ai.Providers;

internal sealed partial class AnthropicProvider(
    IHttpClientFactory httpClientFactory,
    IOptions<AnthropicOptions> options,
    AiSettingsReader settingsReader,
    TimeProvider timeProvider,
    AiTelemetry telemetry,
    ILogger<AnthropicProvider> logger
) : IAiProvider
{
    internal static readonly TimeSpan AttemptTimeout = TimeSpan.FromSeconds(60);

    private static readonly TimeSpan KeyTestTimeout = TimeSpan.FromSeconds(15);

    private static readonly TimeSpan SkippedKeyPause = TimeSpan.FromMinutes(1);

    // The provider reports an exhausted key as a bare 400 without an error code, only the start of the message tells it apart
    private static readonly string[] ExhaustedKeyMessageStarts =
    [
        "Your credit balance is too low",
        "You have reached your specified API usage limits",
        "You have reached your specified workspace API usage limits",
    ];

    private readonly ConcurrentDictionary<Guid, DateTimeOffset> skippedKeys = new();

    public async Task<AiOutcome> CompleteAsync(AiRequest request, CancellationToken cancellationToken = default)
    {
        var settings = await settingsReader.GetAsync(cancellationToken);
        if (settings.Models.GetValueOrDefault(request.ActionKind.Key) is not { Provider: AiProviders.Anthropic, Model: { } model })
        {
            LogModelMissing();
            return new AiOutcome.TechnicalFailure();
        }

        var (outcome, failure) = await CallAsync(settings.Keys, request, model, message => ToOutcome(request, message), cancellationToken);
        return outcome ?? (failure == CallFailure.InputTooLarge ? new AiOutcome.Unusable() : new AiOutcome.TechnicalFailure());
    }

    public async Task<AiTestOutcome> TestKeyAsync(string apiKey, CancellationToken cancellationToken = default)
    {
        using var deadline = new CancellationTokenSource(KeyTestTimeout, timeProvider);
        using var attempt = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken, deadline.Token);
        try
        {
            using var client = CreateClient(apiKey);
            await client.Models.List(new ModelListParams { Limit = 1 }, attempt.Token);
            return new AiTestOutcome(AiTestStatus.Accepted);
        }
        catch (Exception) when (cancellationToken.IsCancellationRequested)
        {
            throw new OperationCanceledException(cancellationToken);
        }
        // Never log or wrap the exceptions: their messages repeat text of the provider, which can contain a part of the key
        catch (AnthropicApiException exception) when (FindRejectionReason(exception) is { } reason)
        {
            LogCallRejected((int)exception.StatusCode, exception.Type?.Raw(), exception.ErrorCode, exception.RequestID);
            return new AiTestOutcome(AiTestStatus.Rejected, reason);
        }
        catch (Exception exception)
        {
            LogCallFailed(exception.GetType().Name);
            return new AiTestOutcome(AiTestStatus.Unavailable);
        }
    }

    public async Task<AiModelTestAnswer> TestModelAsync(AiRequest request, string model, CancellationToken cancellationToken = default)
    {
        // Outside the try: a disturbance of the database says nothing about the provider
        var settings = await settingsReader.ReadAsync(cancellationToken);
        try
        {
            var (answer, failure) = await CallAsync(settings.Keys, request, model, ToTestAnswer, cancellationToken);
            return answer
                ?? failure switch
                {
                    CallFailure.NoUsableKey => new AiModelTestAnswer.Rejected(AiTestReasons.NoUsableKey),
                    CallFailure.ModelUnknown => new AiModelTestAnswer.Rejected(AiTestReasons.UnknownModel),
                    CallFailure.Forbidden => new AiModelTestAnswer.Rejected(AiTestReasons.Forbidden),
                    CallFailure.InputTooLarge or CallFailure.Rejected => new AiModelTestAnswer.Rejected(AiTestReasons.RequestRejected),
                    _ => new AiModelTestAnswer.Unavailable(),
                };
        }
        // Never log or wrap the exception: its message can repeat text of the provider
        catch (Exception exception) when (!cancellationToken.IsCancellationRequested)
        {
            LogCallFailed(exception.GetType().Name);
            return new AiModelTestAnswer.Unavailable();
        }
    }

    // Exactly one of both is set
    private async Task<(TResult? Result, CallFailure? Failure)> CallAsync<TResult>(
        IReadOnlyList<UsableAiKey> keys,
        AiRequest request,
        string model,
        Func<Message, TResult> read,
        CancellationToken cancellationToken
    )
        where TResult : class
    {
        var parameters = CreateParameters(request, model);
        using var deadline = new CancellationTokenSource(AttemptTimeout, timeProvider);
        using var attempt = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken, deadline.Token);
        foreach (var key in keys)
        {
            if (skippedKeys.TryGetValue(key.Id, out var skippedUntil) && timeProvider.GetUtcNow() < skippedUntil)
            {
                continue;
            }

            try
            {
                using var client = CreateClient(key.Value);
                return (read(await client.Messages.Create(parameters, attempt.Token)), null);
            }
            catch (Exception) when (cancellationToken.IsCancellationRequested)
            {
                throw new OperationCanceledException(cancellationToken);
            }
            catch (AnthropicApiException exception) when (IsUnusableKey(exception))
            {
                skippedKeys[key.Id] = timeProvider.GetUtcNow() + SkippedKeyPause;
                LogKeySkipped(key.Position, (int)exception.StatusCode, exception.RequestID);
            }
            catch (AnthropicContentTooLargeException)
            {
                return (null, CallFailure.InputTooLarge);
            }
            // The messages of these exceptions repeat text of the provider, which can contain the input: never log or wrap them
            catch (AnthropicApiException exception)
            {
                LogCallRejected((int)exception.StatusCode, exception.Type?.Raw(), exception.ErrorCode, exception.RequestID);
                return (null, FindFailure(exception.StatusCode));
            }
            catch (Exception exception) when (exception is AnthropicException or OperationCanceledException or IOException or JsonException)
            {
                LogCallFailed(exception.GetType().Name);
                return (null, CallFailure.Unavailable);
            }
        }

        LogKeysUnavailable(keys.Count);
        return (null, CallFailure.NoUsableKey);
    }

    private static CallFailure FindFailure(HttpStatusCode statusCode) =>
        statusCode switch
        {
            HttpStatusCode.NotFound => CallFailure.ModelUnknown,
            HttpStatusCode.Forbidden => CallFailure.Forbidden,
            HttpStatusCode.RequestTimeout or HttpStatusCode.TooManyRequests => CallFailure.Unavailable,
            >= HttpStatusCode.BadRequest and < HttpStatusCode.InternalServerError => CallFailure.Rejected,
            _ => CallFailure.Unavailable,
        };

    // Null if the answer says nothing about the key
    private static string? FindRejectionReason(AnthropicApiException exception) =>
        exception.StatusCode switch
        {
            HttpStatusCode.Unauthorized => AiTestReasons.Invalid,
            _ when IsUnusableKey(exception) => AiTestReasons.Exhausted,
            HttpStatusCode.Forbidden => AiTestReasons.Forbidden,
            HttpStatusCode.RequestTimeout or HttpStatusCode.TooManyRequests => null,
            >= HttpStatusCode.BadRequest and < HttpStatusCode.InternalServerError => AiTestReasons.Other,
            _ => null,
        };

    private static bool IsUnusableKey(AnthropicApiException exception) =>
        exception switch
        {
            AnthropicUnauthorizedException or AnthropicPaymentRequiredException => true,
            AnthropicEnforcedSpendLimitReachedException or AnthropicContractSpendLimitReachedException => true,
            AnthropicBadRequestException { ApiMessage: { } message } => ExhaustedKeyMessageStarts.Any(start =>
                message.StartsWith(start, StringComparison.OrdinalIgnoreCase)
            ),
            _ => false,
        };

    private static MessageCreateParams CreateParameters(AiRequest request, string model) =>
        new()
        {
            Model = model,
            MaxTokens = request.MaxOutputTokens,
            System = request.Instructions,
            Messages = [new UserMessageParam { Content = request.Input }],
            OutputConfig = new OutputConfig { Effort = Effort.Low, Format = new JsonOutputFormat { Schema = request.OutputSchema } },
        };

    // Left out, these settings would come from environment variables or defaults of the SDK
    private AnthropicClient CreateClient(string apiKey) =>
        new()
        {
            HttpClient = httpClientFactory.CreateClient(AnthropicOptions.HttpClientName),
            BaseUrl = EnvironmentUrl.Production,
            ApiKey = apiKey,
            MaxRetries = 0,
            Timeout = AttemptTimeout,
            OpenTelemetry = new OpenTelemetryOptions
            {
                Traces = new()
                {
                    ContentMode = options.Value.RecordsContent ? OpenTelemetryContentMode.Content : OpenTelemetryContentMode.MetadataOnly,
                },
            },
        };

    private AiOutcome ToOutcome(AiRequest request, Message message)
    {
        var (text, stopReason) = ReadText(message);
        var usage = new TokenUsage(message.Model.Raw(), message.Usage.InputTokens, message.Usage.OutputTokens);
        AiOutcome outcome =
            stopReason == StopReason.EndTurn && text is not null
                ? new AiOutcome.Answered(text) { Usage = usage }
                : new AiOutcome.Unusable { Usage = usage };
        telemetry.RecordAnswer(request.ActionKind, outcome is AiOutcome.Answered, usage.InputTokens, usage.OutputTokens);
        if (outcome is AiOutcome.Unusable)
        {
            LogAnswerUnusable(stopReason);
        }

        return outcome;
    }

    private AiModelTestAnswer ToTestAnswer(Message message)
    {
        var (text, stopReason) = ReadText(message);
        if (stopReason == StopReason.EndTurn && text is not null)
        {
            return new AiModelTestAnswer.Answered(text);
        }

        LogAnswerUnusable(stopReason);
        return new AiModelTestAnswer.Rejected(
            stopReason == StopReason.MaxTokens ? AiTestReasons.OutputTruncated : AiTestReasons.AnswerUnusable
        );
    }

    private static (string? Text, StopReason? StopReason) ReadText(Message message) =>
        (
            message.Content.Select(block => block.TryPickText(out var textBlock) ? textBlock.Text : null).LastOrDefault(text => text is not null),
            message.StopReason?.Value()
        );

    private enum CallFailure
    {
        NoUsableKey,
        ModelUnknown,
        Forbidden,
        InputTooLarge,
        Rejected,
        Unavailable,
    }
}
