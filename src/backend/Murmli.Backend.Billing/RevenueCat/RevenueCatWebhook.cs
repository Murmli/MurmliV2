using System.Security.Cryptography;
using System.Text;
using Microsoft.Extensions.Options;
using Murmli.Backend.Billing.Diagnostics;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Billing;

namespace Murmli.Backend.Billing.RevenueCat;

public sealed class RevenueCatWebhook
{
    private readonly MurmliDbContext context;

    private readonly BillingTelemetry telemetry;

    private readonly TimeProvider timeProvider;

    private readonly RevenueCatOptions options;

    internal RevenueCatWebhook(MurmliDbContext context, BillingTelemetry telemetry, TimeProvider timeProvider, IOptions<RevenueCatOptions> options)
    {
        this.context = context;
        this.telemetry = telemetry;
        this.timeProvider = timeProvider;
        this.options = options.Value;
    }

    public async Task<bool> TryStoreAsync(string? authorization, string? signature, byte[] body, CancellationToken cancellationToken = default)
    {
        var isAuthorized = CryptographicOperations.FixedTimeEquals(
            Encoding.UTF8.GetBytes(authorization ?? ""),
            Encoding.UTF8.GetBytes(options.WebhookAuthorization!)
        );
        // Without the short circuit of &&, the answer time would tell which of the two checks failed
        if (!(isAuthorized & IsSigned(signature ?? "", body)))
        {
            return false;
        }

        var now = timeProvider.GetUtcNow();
        context
            .Set<RevenueCatEvent>()
            .Add(
                new RevenueCatEvent
                {
                    Id = Guid.NewGuid(),
                    Body = body,
                    ReceivedAt = now,
                    NextAttemptAt = now,
                }
            );
        await context.SaveChangesAsync(cancellationToken);
        telemetry.RecordEventReceived();
        return true;
    }

    private bool IsSigned(string header, byte[] body)
    {
        var parts = header
            .Split(',')
            .Select(part => part.Trim().Split('=', 2))
            .Where(part => part.Length == 2)
            .ToLookup(part => part[0], part => part[1]);
        byte[] signedContent = [.. Encoding.UTF8.GetBytes($"{parts["t"].FirstOrDefault()}."), .. body];
        var expected = HMACSHA256.HashData(Encoding.UTF8.GetBytes(options.WebhookSigningSecret!), signedContent);
        return CryptographicOperations.FixedTimeEquals(
            Encoding.UTF8.GetBytes(parts["v1"].FirstOrDefault() ?? ""),
            Encoding.UTF8.GetBytes(Convert.ToHexStringLower(expected))
        );
    }
}
