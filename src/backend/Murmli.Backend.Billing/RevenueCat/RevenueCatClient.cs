using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.Text.Json.Serialization;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using Murmli.Backend.Billing.Diagnostics;

namespace Murmli.Backend.Billing.RevenueCat;

internal sealed partial class RevenueCatClient(
    HttpClient httpClient,
    BillingTelemetry telemetry,
    TimeProvider timeProvider,
    IOptions<RevenueCatOptions> options,
    ILogger<RevenueCatClient> logger
)
{
    private static readonly JsonSerializerOptions SerializerOptions = new()
    {
        PropertyNamingPolicy = JsonNamingPolicy.SnakeCaseLower,
        RespectNullableAnnotations = true,
        RespectRequiredConstructorParameters = true,
        NumberHandling = JsonNumberHandling.Strict,
    };

    private readonly string customersPath = $"projects/{Uri.EscapeDataString(options.Value.ProjectId!)}/customers";

    public async Task<IReadOnlyList<RevenueCatSubscription>> GetSubscriptionsAsync(Guid accountId, CancellationToken cancellationToken)
    {
        if (await FindSubscriptionsAsync(accountId, accountId.ToString(), cancellationToken) is { } subscriptions)
        {
            return subscriptions;
        }

        var found = new List<RevenueCatSubscription>();
        foreach (var customer in await SearchCustomersAsync(accountId, cancellationToken))
        {
            found.AddRange(await FindSubscriptionsAsync(accountId, customer.Id, cancellationToken) ?? []);
        }

        return found;
    }

    public async Task DeleteCustomerAsync(Guid accountId, CancellationToken cancellationToken)
    {
        if (await TryDeleteCustomerAsync(accountId, accountId.ToString(), cancellationToken))
        {
            return;
        }

        foreach (var customer in await SearchCustomersAsync(accountId, cancellationToken))
        {
            if (!await TryDeleteCustomerAsync(accountId, customer.Id, cancellationToken))
            {
                throw Fail(accountId, RevenueCatFailure.Rejected, "404", retryAfter: null);
            }
        }
    }

    private Task<List<RevenueCatSubscription>?> FindSubscriptionsAsync(Guid accountId, string customerId, CancellationToken cancellationToken) =>
        ReadPagesAsync<RevenueCatSubscription>(
            accountId,
            $"{customersPath}/{Uri.EscapeDataString(customerId)}/subscriptions?limit=100",
            cancellationToken
        );

    private async Task<List<RevenueCatCustomer>> SearchCustomersAsync(Guid accountId, CancellationToken cancellationToken)
    {
        // Without a customer the search answers with an empty list, so a 404 means a wrong project
        var customers = await ReadPagesAsync<RevenueCatCustomer>(accountId, $"{customersPath}?search={accountId}", cancellationToken)
            ?? throw Fail(accountId, RevenueCatFailure.Rejected, "404", retryAfter: null);
        // A hit with the id of another account belongs to that account, whatever matched
        return [.. customers.Where(customer => !Guid.TryParseExact(customer.Id, "D", out var otherAccountId) || otherAccountId == accountId)];
    }

    // False for a 404, any other failure throws
    private async Task<bool> TryDeleteCustomerAsync(Guid accountId, string customerId, CancellationToken cancellationToken)
    {
        using var response = await SendAsync(
            accountId,
            HttpMethod.Delete,
            $"{customersPath}/{Uri.EscapeDataString(customerId)}",
            cancellationToken
        );
        return response is not null;
    }

    private async Task<List<TItem>?> ReadPagesAsync<TItem>(Guid accountId, string firstPage, CancellationToken cancellationToken)
    {
        var items = new List<TItem>();
        for (var nextPage = firstPage; nextPage is not null;)
        {
            using var response = await SendAsync(accountId, HttpMethod.Get, nextPage, cancellationToken);
            if (response is null)
            {
                return null;
            }

            RevenueCatPage<TItem>? page;
            try
            {
                page = await response.Content.ReadFromJsonAsync<RevenueCatPage<TItem>>(SerializerOptions, cancellationToken);
            }
            catch (JsonException)
            {
                page = null;
            }

            if (page is null)
            {
                throw Fail(accountId, RevenueCatFailure.Unreadable, nameof(JsonException), retryAfter: null);
            }

            items.AddRange(page.Items);
            nextPage = page.NextPage;
        }

        return items;
    }

    // Null for a 404
    private async Task<HttpResponseMessage?> SendAsync(Guid accountId, HttpMethod method, string path, CancellationToken cancellationToken)
    {
        HttpResponseMessage response;
        try
        {
            using var request = new HttpRequestMessage(method, path);
            response = await httpClient.SendAsync(request, cancellationToken);
        }
        catch (HttpRequestException exception)
        {
            throw Fail(accountId, RevenueCatFailure.Unreachable, exception.HttpRequestError.ToString(), retryAfter: null);
        }
        catch (TaskCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            throw Fail(accountId, RevenueCatFailure.Timeout, nameof(TaskCanceledException), retryAfter: null);
        }

        if (response.IsSuccessStatusCode)
        {
            return response;
        }

        using (response)
        {
            var retryAfter = response.Headers.RetryAfter;
            return response.StatusCode switch
            {
                HttpStatusCode.NotFound => null,
                HttpStatusCode.TooManyRequests => throw Fail(
                    accountId,
                    RevenueCatFailure.RateLimited,
                    "429",
                    retryAfter?.Delta ?? retryAfter?.Date - timeProvider.GetUtcNow() ?? TimeSpan.Zero
                ),
                HttpStatusCode.Locked => throw Fail(accountId, RevenueCatFailure.Locked, "423", retryAfter: null),
                >= HttpStatusCode.InternalServerError => throw Fail(
                    accountId,
                    RevenueCatFailure.ServerError,
                    $"{(int)response.StatusCode}",
                    retryAfter: null
                ),
                _ => throw Fail(accountId, RevenueCatFailure.Rejected, $"{(int)response.StatusCode}", retryAfter: null),
            };
        }
    }

    private RevenueCatUnavailableException Fail(Guid accountId, RevenueCatFailure failure, string reason, TimeSpan? retryAfter)
    {
        telemetry.RecordRevenueCatFailure(failure);
        // Repeating cannot repair a rejected request, a human has to
        LogRequestFailed(failure == RevenueCatFailure.Rejected ? LogLevel.Error : LogLevel.Warning, accountId, reason);
        return new RevenueCatUnavailableException(retryAfter);
    }
}
