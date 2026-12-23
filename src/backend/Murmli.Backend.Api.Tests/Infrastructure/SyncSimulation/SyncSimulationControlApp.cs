using System.Text.Json.Nodes;
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Builder;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Http.HttpResults;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Hosting;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Time.Testing;
using Murmli.Backend.Ai.ItemRefinements;
using Murmli.Backend.Billing.Credits;
using Murmli.Backend.Data;
using Murmli.Backend.Sync.Accounts;
using Murmli.Backend.Sync.Cleanup;
using Murmli.Backend.Sync.DataTypes;
using Murmli.Backend.Sync.Writing;

namespace Murmli.Backend.Api.Tests.Infrastructure.SyncSimulation;

internal sealed partial class SyncSimulationControlApp : IAsyncDisposable
{
    private static readonly long LatestUnixMilliseconds = DateTimeOffset.MaxValue.ToUnixTimeMilliseconds();

    private readonly WebApplication application;

    private SyncSimulationControlApp(WebApplication application, HttpClient httpClient)
    {
        this.application = application;
        HttpClient = httpClient;
    }

    public HttpClient HttpClient { get; }

    public string Url => application.Urls.Single();

    public static async Task<SyncSimulationControlApp> StartAsync(
        IReadOnlyList<string> apiUrls,
        FakeTimeProvider timeProvider,
        DatabaseAdministration administration,
        AiProviderHttpMessageHandler aiProvider,
        AccountAccessControl accountAccess,
        RevenueCatHttpMessageHandler revenueCat,
        IServiceProvider apiServices
    )
    {
        var builder = WebApplication.CreateBuilder(new WebApplicationOptions { EnvironmentName = Environments.Production });
        builder.WebHost.UseUrls("http://127.0.0.1:0");
        builder.Logging.SetMinimumLevel(LogLevel.Warning);
        var application = builder.Build();
        var clockGate = new Lock();
        application.MapGet(
            "/environment",
            async () =>
                TypedResults.Ok(
                    new SyncSimulationEnvironmentResponse(
                        apiUrls,
                        timeProvider.GetUtcNow().ToUnixTimeMilliseconds(),
                        await administration.ReadDatabaseIdentityAsync()
                    )
                )
        );
        application.MapPost(
            "/tokens",
            Results<Ok<SyncSimulationTokenResponse>, BadRequest> (SyncSimulationTokenRequest request) =>
                string.IsNullOrWhiteSpace(request.Subject)
                    ? TypedResults.BadRequest()
                    : TypedResults.Ok(new SyncSimulationTokenResponse(TestTokens.Create(request.Subject, issuedAt: timeProvider.GetUtcNow())))
        );
        application.MapPost(
            "/clock",
            Results<Ok<SyncSimulationClockResponse>, BadRequest> (SyncSimulationClockRequest request) =>
            {
                lock (clockGate)
                {
                    var now = timeProvider.GetUtcNow().ToUnixTimeMilliseconds();
                    long target;
                    switch (request)
                    {
                        case { AdvanceMilliseconds: { } advance, SetUnixMilliseconds: null } when advance >= -now && advance <= LatestUnixMilliseconds - now:
                            target = now + advance;
                            break;
                        case { AdvanceMilliseconds: null, SetUnixMilliseconds: { } unixMilliseconds } when unixMilliseconds >= 0 && unixMilliseconds <= LatestUnixMilliseconds:
                            target = unixMilliseconds;
                            break;
                        default:
                            return TypedResults.BadRequest();
                    }

                    var targetTime = DateTimeOffset.FromUnixTimeMilliseconds(target);
                    if (target >= now)
                    {
                        timeProvider.SetUtcNow(targetTime);
                    }
                    else
                    {
                        timeProvider.AdjustTime(targetTime);
                    }

                    return TypedResults.Ok(new SyncSimulationClockResponse(target));
                }
            }
        );
        application.MapPost(
            "/cleanup",
            async Task<NoContent> (CancellationToken cancellationToken) =>
            {
                await apiServices.GetRequiredService<SyncCleanupRunner>().RunAsync(cancellationToken);
                return TypedResults.NoContent();
            }
        );
        application.MapPost(
            "/ai-provider",
            Results<NoContent, BadRequest> (SyncSimulationAiProviderRequest request) =>
            {
                switch (request)
                {
                    case { Outcome: "articles", Articles: { Count: > 0 } articles }:
                        aiProvider.AnswerWithText(new JsonObject { ["articles"] = articles }.ToJsonString());
                        break;
                    case { Outcome: "unusable", Articles: null }:
                        aiProvider.AnswerWithText("unusable");
                        break;
                    case { Outcome: "outage", Articles: null }:
                        aiProvider.AnswerWithOutage();
                        break;
                    default:
                        return TypedResults.BadRequest();
                }

                return TypedResults.NoContent();
            }
        );
        application.MapPost(
            "/item-refinement",
            async Task<NoContent> (CancellationToken cancellationToken) =>
            {
                await apiServices.GetRequiredService<ItemRefinementRunner>().RunAsync(cancellationToken);
                return TypedResults.NoContent();
            }
        );
        application.MapPost(
            "/credits",
            async Task<Results<NoContent, BadRequest, NotFound>> (SyncSimulationCreditsRequest request, CancellationToken cancellationToken) =>
            {
                if (request is not { Subject: { } subject, Amount: > 0 and var amount } || string.IsNullOrWhiteSpace(subject))
                {
                    return TypedResults.BadRequest();
                }

                await using var scope = apiServices.CreateAsyncScope();
                if (await FindAccountIdAsync(scope.ServiceProvider, subject, cancellationToken) is not { } accountId)
                {
                    return TypedResults.NotFound();
                }

                var subscriptionId = Guid.NewGuid().ToString();
                await scope
                    .ServiceProvider.GetRequiredService<CreditLedger>()
                    .ExecuteAsync(
                        accountId,
                        (balance, attemptCancellationToken) =>
                            balance.TryGrantQuotaAsync(subscriptionId, balance.Now, balance.Now.AddYears(1), amount, attemptCancellationToken),
                        cancellationToken
                    );
                return TypedResults.NoContent();
            }
        );
        application.MapPost(
            "/subscription",
            async Task<Results<NoContent, BadRequest, NotFound>> (SyncSimulationSubscriptionRequest request, CancellationToken cancellationToken) =>
            {
                if (string.IsNullOrWhiteSpace(request.Subject))
                {
                    return TypedResults.BadRequest();
                }

                await using var scope = apiServices.CreateAsyncScope();
                if (await FindAccountIdAsync(scope.ServiceProvider, request.Subject, cancellationToken) is not { } accountId)
                {
                    return TypedResults.NotFound();
                }

                var startDay = (timeProvider.GetUtcNow() - RevenueCatSteps.Start).TotalDays;
                revenueCat.SetSubscriptions(accountId, RevenueCatSteps.CreateSubscription(Guid.NewGuid().ToString(), startDay, startDay + 30));
                return TypedResults.NoContent();
            }
        );
        application.MapPost(
            "/account-access",
            async Task<Results<NoContent, BadRequest, NotFound>> (SyncSimulationAccountAccessRequest request, CancellationToken cancellationToken) =>
            {
                if (
                    request is not
                    {
                        Subject: { } subject,
                        MayWrite: { } mayWrite,
                        MayShare: { } mayShare,
                        MayTakeOverOwnership: { } mayTakeOverOwnership,
                    }
                    || string.IsNullOrWhiteSpace(subject)
                )
                {
                    return TypedResults.BadRequest();
                }

                await using var scope = apiServices.CreateAsyncScope();
                if (await FindAccountIdAsync(scope.ServiceProvider, subject, cancellationToken) is not { } accountId)
                {
                    return TypedResults.NotFound();
                }

                accountAccess.Set(accountId, new TestAccountAccess(mayWrite, mayShare, mayTakeOverOwnership));
                await scope.ServiceProvider.GetRequiredService<SyncAccountLifecycle>().RefreshAccountStatusAsync(accountId, cancellationToken);
                return TypedResults.NoContent();
            }
        );
        application.MapPost(
            "/server-writes",
            async Task<Results<Ok<SyncSimulationServerWriteResponse>, BadRequest, NotFound>> (
                SyncSimulationServerWriteRequest request,
                CancellationToken cancellationToken
            ) =>
            {
                if (
                    request is not
                    {
                        Subject: { } subject,
                        Command: { Kind: { } kind, ScopeId: { } scopeId, DataType: { } dataType, RecordId: { } recordId } command,
                    }
                    || string.IsNullOrWhiteSpace(subject)
                )
                {
                    return TypedResults.BadRequest();
                }

                await using var scope = apiServices.CreateAsyncScope();
                if (await FindAccountIdAsync(scope.ServiceProvider, subject, cancellationToken) is not { } onBehalfOfAccountId)
                {
                    return TypedResults.NotFound();
                }

                var result = await scope
                    .ServiceProvider.GetRequiredService<SyncServerWriter>()
                    .WriteAsync(
                        new SyncServerCommand(
                            Guid.NewGuid(),
                            SyncActor.OnBehalfOf(onBehalfOfAccountId),
                            new SyncCommandKind(kind),
                            scopeId,
                            dataType,
                            recordId,
                            command.Fields
                        ),
                        cancellationToken
                    );
                return TypedResults.Ok(new SyncSimulationServerWriteResponse(result.Status, result.Reason, result.Cause));
            }
        );
        application.MapPost(
            "/snapshots/{name}",
            async Task<Results<NoContent, BadRequest>> (string name) =>
            {
                if (!SnapshotName().IsMatch(name))
                {
                    return TypedResults.BadRequest();
                }

                await administration.CreateSnapshotAsync(name);
                return TypedResults.NoContent();
            }
        );
        application.MapPost(
            "/snapshots/{name}/restore",
            async Task<Results<NoContent, BadRequest, NotFound>> (string name) =>
            {
                if (!SnapshotName().IsMatch(name))
                {
                    return TypedResults.BadRequest();
                }

                return await administration.RestoreSnapshotAsync(name) ? TypedResults.NoContent() : TypedResults.NotFound();
            }
        );
        await application.StartAsync(TestContext.Current.CancellationToken);
        return new SyncSimulationControlApp(application, new HttpClient { BaseAddress = new Uri(application.Urls.Single()) });
    }

    public async ValueTask DisposeAsync()
    {
        HttpClient.Dispose();
        await application.StopAsync(TestContext.Current.CancellationToken);
        await application.DisposeAsync();
    }

    private static Task<Guid?> FindAccountIdAsync(IServiceProvider services, string subject, CancellationToken cancellationToken) =>
        services
            .GetRequiredService<MurmliDbContext>()
            .Users.Where(user => user.AuthUserId == subject)
            .Select(user => (Guid?)user.Id)
            .SingleOrDefaultAsync(cancellationToken);

    [GeneratedRegex(@"\A[a-z0-9_]{1,25}\z")]
    private static partial Regex SnapshotName();
}
