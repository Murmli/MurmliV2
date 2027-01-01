using Microsoft.EntityFrameworkCore;
using Murmli.Backend.Billing.Settings;
using Murmli.Backend.Data;
using Murmli.Backend.Data.Ai;
using Murmli.Backend.Data.Apps;
using Murmli.Backend.Data.Billing;
using Murmli.Backend.Data.Identity;

namespace Murmli.Backend.Api.Admin;

// Merges in memory: in a UNION every area would have to fill the columns of all others
internal sealed class AdminChangeLogReader(MurmliDbContext context, AdminAccountReader accountReader, BillingSettingsReader settingsReader)
{
    private const int EntriesPerPage = 50;

    private IReadOnlyDictionary<string, IQueryable<LoggedChange>> ChangesByArea =>
        field ??= new Dictionary<string, IQueryable<LoggedChange>>
        {
            [AdminChangeLogArea.BillingSettings] = context
                .Set<BillingSettingChange>()
                .Select(change => new LoggedChange
                {
                    Id = change.Id,
                    ChangedAt = change.ChangedAt,
                    AuthorAccountId = change.AccountId,
                    AccountId = null,
                    Entry = new BillingSettingLogEntryResponse(
                        change.SettingName,
                        FindValueKind(settingsReader, change.SettingName),
                        change.OldValue,
                        change.NewValue
                    ),
                }),
            [AdminChangeLogArea.AiPrices] = context
                .Set<AiModelPriceChange>()
                .Select(change => new LoggedChange
                {
                    Id = change.Id,
                    ChangedAt = change.ChangedAt,
                    AuthorAccountId = change.AccountId,
                    AccountId = null,
                    Entry = new AiPriceLogEntryResponse(
                        change.Model,
                        AiModelPriceEditor.FindState(change.OldValidFrom, change.OldInputPerMillionTokens, change.OldOutputPerMillionTokens),
                        AiModelPriceEditor.FindState(change.NewValidFrom, change.NewInputPerMillionTokens, change.NewOutputPerMillionTokens)
                    ),
                }),
            [AdminChangeLogArea.AiModels] = context
                .Set<AiActionModelChange>()
                .Select(change => new LoggedChange
                {
                    Id = change.Id,
                    ChangedAt = change.ChangedAt,
                    AuthorAccountId = change.AccountId,
                    AccountId = null,
                    Entry = new AiModelLogEntryResponse(
                        change.ActionKind,
                        change.OldProvider == null || change.OldModel == null
                            ? null
                            : new AiModelChoiceResponse(change.OldProvider, change.OldModel),
                        new AiModelChoiceResponse(change.NewProvider, change.NewModel)
                    ),
                }),
            [AdminChangeLogArea.AiKeys] = context
                .Set<AiProviderKeyChange>()
                .Select(change => new LoggedChange
                {
                    Id = change.Id,
                    ChangedAt = change.ChangedAt,
                    AuthorAccountId = change.AccountId,
                    AccountId = null,
                    Entry = new AiKeyLogEntryResponse(
                        change.Provider,
                        change.Name,
                        change.LastCharacters,
                        change.OldPosition,
                        change.NewPosition
                    ),
                }),
            [AdminChangeLogArea.AiPause] = context
                .Set<AiPauseChange>()
                .Select(change => new LoggedChange
                {
                    Id = change.Id,
                    ChangedAt = change.ChangedAt,
                    AuthorAccountId = change.AccountId,
                    AccountId = null,
                    Reason = change.Reason,
                    Entry = new AiPauseLogEntryResponse(change.IsPaused),
                }),
            [AdminChangeLogArea.AdminRole] = context
                .Set<AdminRoleChange>()
                .Select(change => new LoggedChange
                {
                    Id = change.Id,
                    ChangedAt = change.ChangedAt,
                    AuthorAccountId = change.AuthorAccountId,
                    AccountId = change.AccountId,
                    Entry = new AdminRoleLogEntryResponse(change.IsGranted),
                }),
            [AdminChangeLogArea.AiLock] = context
                .Set<AiLockChange>()
                .Select(change => new LoggedChange
                {
                    Id = change.Id,
                    ChangedAt = change.ChangedAt,
                    AuthorAccountId = change.AuthorAccountId,
                    AccountId = change.AccountId,
                    Reason = change.Reason,
                    Entry = new AiLockLogEntryResponse(change.IsLocked),
                }),
            [AdminChangeLogArea.AccountLock] = context
                .Set<AccountLockChange>()
                .Select(change => new LoggedChange
                {
                    Id = change.Id,
                    ChangedAt = change.ChangedAt,
                    AuthorAccountId = change.AuthorAccountId,
                    AccountId = change.AccountId,
                    Reason = change.Reason,
                    Entry = new AccountLockLogEntryResponse(change.IsLocked),
                }),
            [AdminChangeLogArea.CreditCorrections] = context
                .Set<CreditCorrection>()
                .Join(
                    context.Set<CreditBooking>(),
                    correction => correction.BookingId,
                    booking => booking.Id,
                    (correction, booking) =>
                        new LoggedChange
                        {
                            Id = booking.Id,
                            ChangedAt = booking.BookedAt,
                            AuthorAccountId = correction.AuthorAccountId,
                            AccountId = booking.AccountId,
                            Reason = correction.Reason,
                            Entry = new CreditCorrectionLogEntryResponse(booking.Amount),
                        }
                ),
            [AdminChangeLogArea.MinimumAppVersion] = context
                .Set<MinimumAppVersionChange>()
                .Select(change => new LoggedChange
                {
                    Id = change.Id,
                    ChangedAt = change.ChangedAt,
                    AuthorAccountId = change.AccountId,
                    AccountId = null,
                    Reason = change.Reason,
                    Entry = new MinimumAppVersionLogEntryResponse(change.Platform, change.OldVersion, change.NewVersion),
                }),
        };

    public bool IsArea(string area) => ChangesByArea.ContainsKey(area);

    public async Task<AdminChangeLogResponse> ReadAsync(
        string? area,
        Guid? authorAccountId,
        AdminChangeLogPosition? before,
        CancellationToken cancellationToken = default
    )
    {
        var entries = new List<PositionedEntry>();
        foreach (var changes in ChangesByArea.Where(source => area is null || source.Key == area).Select(source => source.Value))
        {
            entries.AddRange(await ReadAsync(changes, authorAccountId, before, cancellationToken));
        }

        // Guid sorts like uuid in Postgres
        var page = entries.OrderByDescending(entry => entry.Position.ChangedAt).ThenByDescending(entry => entry.Position.Id).Take(EntriesPerPage).ToList();
        return new AdminChangeLogResponse(
            [.. page.Select(entry => entry.Entry)],
            entries.Count > EntriesPerPage ? AdminChangeLogCursor.Encode(page[^1].Position) : null
        );
    }

    public Task<IReadOnlyList<AdminAccountNameResponse>> ListAuthorsAsync(CancellationToken cancellationToken = default)
    {
        var authorAccountIds = ChangesByArea.Values.Select(changes => changes.Select(change => change.AuthorAccountId)).Aggregate(Queryable.Union);
        return accountReader.ListAsync(user => authorAccountIds.Contains(user.Id), cancellationToken);
    }

    private async Task<IEnumerable<PositionedEntry>> ReadAsync(
        IQueryable<LoggedChange> changes,
        Guid? authorAccountId,
        AdminChangeLogPosition? before,
        CancellationToken cancellationToken
    )
    {
        if (authorAccountId is not null)
        {
            changes = changes.Where(change => change.AuthorAccountId == authorAccountId);
        }

        if (before is not null)
        {
            changes = changes.Where(change =>
                EF.Functions.LessThan(ValueTuple.Create(change.ChangedAt, change.Id), ValueTuple.Create(before.ChangedAt, before.Id))
            );
        }

        var rows = await changes
            .OrderByDescending(change => change.ChangedAt)
            .ThenByDescending(change => change.Id)
            // One more than the page shows whether there are others
            .Take(EntriesPerPage + 1)
            .LeftJoin(
                context.Users,
                change => change.AuthorAccountId,
                author => author.Id,
                (change, author) => new { Change = change, ChangedBy = author == null ? null : author.DisplayName }
            )
            .LeftJoin(
                context.Users,
                row => row.Change.AccountId,
                account => account.Id,
                (row, account) =>
                    new
                    {
                        row.Change,
                        row.ChangedBy,
                        Account = account == null ? null : new AdminAccountNameResponse(account.Id, account.DisplayName),
                    }
            )
            .ToListAsync(cancellationToken);
        return rows.Select(row => new PositionedEntry(
            new AdminChangeLogPosition(row.Change.ChangedAt, row.Change.Id),
            row.Change.Entry with
            {
                ChangedAt = row.Change.ChangedAt.ToUnixTimeMilliseconds(),
                ChangedBy = row.ChangedBy,
                Reason = row.Change.Reason,
                Account = row.Account,
            }
        ));
    }

    // An expression tree cannot contain ?.
    private static string? FindValueKind(BillingSettingsReader settingsReader, string settingName) => settingsReader.FindKind(settingName)?.Key;

    private sealed class LoggedChange
    {
        public required Guid Id { get; init; }

        public required DateTimeOffset ChangedAt { get; init; }

        public required Guid? AuthorAccountId { get; init; }

        public required Guid? AccountId { get; init; }

        public string? Reason { get; init; }

        public required AdminChangeLogEntryResponse Entry { get; init; }
    }

    private sealed record PositionedEntry(AdminChangeLogPosition Position, AdminChangeLogEntryResponse Entry);
}
