using System.Collections.Concurrent;
using System.Text.Json;
using Anthropic;
using Anthropic.Core;
using Anthropic.Core.Telemetry;
using Anthropic.Exceptions;
using Anthropic.Models;
using Anthropic.Models.Messages;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Ai.Diagnostics;

namespace Murmli.Backend.Ai.Providers;

internal sealed partial class AnthropicProvider(
    IHttpClientFactory httpClientFactory,
    IOptions<AnthropicOptions> options,
    TimeProvider timeProvider,
    AiTelemetry telemetry,
    ILogger<AnthropicProvider> logger
) : IAiProvider
{
    private static readonly TimeSpan AttemptTimeout = TimeSpan.FromSeconds(60);

    private static readonly TimeSpan SkippedKeyPause = TimeSpan.FromMinutes(1);

    // The provider reports an exhausted key as a bare 400 without an error code, only the start of the message tells it apart
    private static readonly string[] ExhaustedKeyMessageStarts =
    [
        "Your credit balance is too low",
        "You have reached your specified API usage limits",
        "You have reached your specified workspace API usage limits",
    ];

    private readonly ConcurrentDictionary<int, DateTimeOffset> skippedKeys = new();

    public async Task<AiOutcome> CompleteAsync(AiRequest request, CancellationToken cancellationToken = default)
    {
        var parameters = CreateParameters(request);
        var apiKeys = options.Value.ApiKeys!.Split(',', StringSplitOptions.TrimEntries);
        using var deadline = new CancellationTokenSource(AttemptTimeout, timeProvider);
        using var attempt = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken, deadline.Token);
        for (var index = 0; index < apiKeys.Length; index++)
        {
            if (skippedKeys.TryGetValue(index, out var skippedUntil) && timeProvider.GetUtcNow() < skippedUntil)
            {
                continue;
            }

            try
            {
                using var client = CreateClient(apiKeys[index]);
                return ToOutcome(request, await client.Messages.Create(parameters, attempt.Token));
            }
            catch (Exception) when (cancellationToken.IsCancellationRequested)
            {
                throw new OperationCanceledException(cancellationToken);
            }
            catch (AnthropicApiException exception) when (IsUnusableKey(exception))
            {
                skippedKeys[index] = timeProvider.GetUtcNow() + SkippedKeyPause;
                LogKeySkipped(index + 1, (int)exception.StatusCode, exception.RequestID);
            }
            catch (AnthropicContentTooLargeException)
            {
                return new AiOutcome.Unusable();
            }
            // The messages of these exceptions repeat text of the provider, which can contain the input: never log or wrap them
            catch (AnthropicApiException exception)
            {
                LogCallRejected((int)exception.StatusCode, exception.Type?.Raw(), exception.ErrorCode, exception.RequestID);
                return new AiOutcome.TechnicalFailure();
            }
            catch (Exception exception) when (exception is AnthropicException or OperationCanceledException or IOException or JsonException)
            {
                LogCallFailed(exception.GetType().Name);
                return new AiOutcome.TechnicalFailure();
            }
        }

        LogKeysUnavailable(apiKeys.Length);
        return new AiOutcome.TechnicalFailure();
    }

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

    private MessageCreateParams CreateParameters(AiRequest request) =>
        new()
        {
            Model = options.Value.Model!,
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
        var text = message.Content.Select(block => block.TryPickText(out var textBlock) ? textBlock.Text : null).LastOrDefault(text => text is not null);
        var stopReason = message.StopReason?.Value();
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
}
