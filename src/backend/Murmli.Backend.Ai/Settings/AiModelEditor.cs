using System.Diagnostics;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Options;
using Murmli.Backend.Ai.ItemRefinements;
using Murmli.Backend.Ai.Providers;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Ai;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Sync.Configuration;

namespace Murmli.Backend.Ai.Settings;

// Works on the tables instead of the models AiSettingsReader holds, which may be older than a change just made
public sealed class AiModelEditor
{
    private readonly MurmliDbContext context;

    private readonly ItemRefiner itemRefiner;

    private readonly TimeProvider timeProvider;

    private readonly IOptions<SyncOptions> options;

    internal AiModelEditor(MurmliDbContext context, ItemRefiner itemRefiner, TimeProvider timeProvider, IOptions<SyncOptions> options)
    {
        this.context = context;
        this.itemRefiner = itemRefiner;
        this.timeProvider = timeProvider;
        this.options = options;
    }

    public static TimeSpan AppliesWithin => AiKeyEditor.AppliesWithin;

    public async Task<AiModelOverview> GetAllAsync(CancellationToken cancellationToken = default)
    {
        var models = await context
            .Set<AiActionModel>()
            .ToDictionaryAsync(entry => entry.ActionKind, entry => new AiModelChoice(entry.Provider, entry.Model), cancellationToken);
        var changes = await context
            .Set<AiActionModelChange>()
            .OrderByDescending(change => change.ChangedAt)
            .ThenByDescending(change => change.Id)
            .LeftJoin(
                context.Users,
                change => change.AccountId,
                user => user.Id,
                (change, user) =>
                    new AiModelChangeInfo(
                        change.ActionKind,
                        change.OldProvider == null || change.OldModel == null ? null : new AiModelChoice(change.OldProvider, change.OldModel),
                        new AiModelChoice(change.NewProvider, change.NewModel),
                        change.ChangedAt,
                        user == null ? null : user.DisplayName
                    )
            )
            .ToListAsync(cancellationToken);
        return new AiModelOverview(
            [.. CreditActionKind.Items.Select(actionKind => new AiModelInfo(actionKind, models.GetValueOrDefault(actionKind.Key)))],
            changes
        );
    }

    // The expected model is the one the person saw, null for none
    public async Task<AiModelChangeResult> ChangeAsync(
        CreditActionKind actionKind,
        AiModelChoice model,
        AiModelChoice? expectedModel,
        Guid accountId,
        CancellationToken cancellationToken = default
    )
    {
        var entry = await context.Set<AiActionModel>().SingleOrDefaultAsync(entry => entry.ActionKind == actionKind.Key, cancellationToken);
        if ((entry is null ? null : new AiModelChoice(entry.Provider, entry.Model)) != expectedModel)
        {
            return new AiModelChangeResult(AiSettingsChangeStatus.Conflict);
        }

        if (model == expectedModel)
        {
            return new AiModelChangeResult(AiSettingsChangeStatus.Stored);
        }

        var test = await actionKind.Switch(refineShoppingListItem: () => itemRefiner.TestAsync(model.Model, cancellationToken));
        switch (test.Status)
        {
            case AiTestStatus.Accepted:
                break;
            case AiTestStatus.Rejected:
                return new AiModelChangeResult(AiSettingsChangeStatus.NotAccepted, test.Reason);
            case AiTestStatus.Unavailable:
                return new AiModelChangeResult(AiSettingsChangeStatus.ProviderUnavailable);
            default:
                throw new UnreachableException();
        }

        if (entry is null)
        {
            context.Add(
                new AiActionModel
                {
                    ActionKind = actionKind.Key,
                    Provider = model.Provider,
                    Model = model.Model,
                }
            );
        }
        else
        {
            entry.Provider = model.Provider;
            entry.Model = model.Model;
        }

        var change = new AiActionModelChange
        {
            Id = Guid.NewGuid(),
            ActionKind = actionKind.Key,
            AccountId = accountId,
            ChangedAt = timeProvider.GetUtcNow(),
            OldProvider = expectedModel?.Provider,
            OldModel = expectedModel?.Model,
            NewProvider = model.Provider,
            NewModel = model.Model,
        };
        return new AiModelChangeResult(
            await AiSettingsWriter.StoreAsync(context, change, change.Id, options.Value.LockTimeout, cancellationToken)
        );
    }
}
