using System.Diagnostics;
using Npgsql;

namespace Murmli.Backend.Api.Tests.Infrastructure;

internal sealed class DatabaseAdministration(string connectionString)
{
    private static readonly TimeSpan LockWaiterTimeout = TimeSpan.FromSeconds(10);

    private static readonly TimeSpan LockWaiterPollInterval = TimeSpan.FromMilliseconds(20);

    private static readonly TimeSpan LiveListenerTimeout = TimeSpan.FromSeconds(10);

    private const string LiveListenerApplicationName = "murmli-live-listener";

    // An idle listener last ran its LISTEN or, after a self-check, its probe
    private const string ListeningLiveListenersQuery = """
        SELECT count(*) FROM pg_stat_activity
        WHERE datname = @database AND application_name = @application AND state = 'idle'
        AND (query = 'LISTEN murmli_sync_live' OR query LIKE 'SELECT pg_notify(%')
        """;

    private const string InsertAiActionModel = "INSERT INTO ai.action_models (action_kind, provider, model) VALUES (@actionKind, @provider, @model)";

    private const string InsertAiModelPrice = """
        INSERT INTO ai.model_prices (id, model, valid_from, input_per_million_tokens, output_per_million_tokens)
        VALUES (gen_random_uuid(), @model, @validFrom, @inputPerMillionTokens, @outputPerMillionTokens)
        """;

    private readonly NpgsqlConnectionStringBuilder connectionStringBuilder = new(connectionString) { Pooling = false };

    private readonly NpgsqlConnectionStringBuilder maintenanceConnectionStringBuilder = new(connectionString)
    {
        Database = "postgres",
        Pooling = false,
    };

    public async Task<Guid> ReadDatabaseIdentityAsync()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(cancellationToken);
        await using var command = new NpgsqlCommand("SELECT value FROM sync.database_identity", connection);
        return Assert.IsType<Guid>(await command.ExecuteScalarAsync(cancellationToken));
    }

    public async Task CreateSnapshotAsync(string snapshotName)
    {
        var snapshotDatabase = GetSnapshotDatabase(snapshotName);
        await using var connection = new NpgsqlConnection(maintenanceConnectionStringBuilder.ConnectionString);
        await connection.OpenAsync(TestContext.Current.CancellationToken);
        await ExecuteAsync(connection, $"DROP DATABASE IF EXISTS \"{snapshotDatabase}\"");
        // The live listener reconnects at once, the copy would then fail with "source database is being accessed by other users"
        try
        {
            await SetConnectionsAllowedAsync(false);
            await ExecuteAsync(connection, $"CREATE DATABASE \"{snapshotDatabase}\" TEMPLATE \"{connectionStringBuilder.Database}\"");
        }
        finally
        {
            await SetConnectionsAllowedAsync(true);
        }
    }

    public async Task SetConnectionsAllowedAsync(bool allowed)
    {
        await using var connection = new NpgsqlConnection(maintenanceConnectionStringBuilder.ConnectionString);
        await connection.OpenAsync(TestContext.Current.CancellationToken);
        await ExecuteAsync(connection, $"ALTER DATABASE \"{connectionStringBuilder.Database}\" WITH ALLOW_CONNECTIONS {(allowed ? "true" : "false")}");
        if (!allowed)
        {
            await ExecuteAsync(
                connection,
                "SELECT pg_terminate_backend(pid) FROM pg_stat_activity WHERE datname = @database",
                ("database", connectionStringBuilder.Database!)
            );
        }
    }

    public async Task<bool> RestoreSnapshotAsync(string snapshotName)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var snapshotDatabase = GetSnapshotDatabase(snapshotName);
        await using var connection = new NpgsqlConnection(maintenanceConnectionStringBuilder.ConnectionString);
        await connection.OpenAsync(cancellationToken);
        await using var existsCommand = new NpgsqlCommand("SELECT EXISTS (SELECT FROM pg_database WHERE datname = @snapshot)", connection);
        existsCommand.Parameters.AddWithValue("snapshot", snapshotDatabase);
        if (!Assert.IsType<bool>(await existsCommand.ExecuteScalarAsync(cancellationToken)))
        {
            return false;
        }

        await ExecuteAsync(connection, $"DROP DATABASE \"{connectionStringBuilder.Database}\" WITH (FORCE)");
        await ExecuteAsync(connection, $"CREATE DATABASE \"{connectionStringBuilder.Database}\" TEMPLATE \"{snapshotDatabase}\"");
        await RotateDatabaseIdentityAsync();
        return true;
    }

    public Task RotateDatabaseIdentityAsync() => UpdateSingleRowAsync("UPDATE sync.database_identity SET value = gen_random_uuid()");

    public Task RaiseTombstoneFloorAsync(Guid scopeId, long floor) =>
        UpdateSingleRowAsync("UPDATE sync.scopes SET tombstone_floor = @floor WHERE id = @target", ("floor", floor), ("target", scopeId));

    public Task HoldCleanupLeaseAsync(DateTimeOffset expiresAt) =>
        UpdateSingleRowAsync(
            "UPDATE sync.cleanup_lease SET holder = @holder, expires_at = @expiresAt WHERE singleton",
            ("holder", Guid.NewGuid()),
            ("expiresAt", expiresAt)
        );

    public Task ClearLastRequestAsync(Guid userId) =>
        UpdateSingleRowAsync("UPDATE identity.users SET last_request_on = NULL WHERE id = @target", ("target", userId));

    public Task ClearDisplayNameAsync(Guid userId) =>
        UpdateSingleRowAsync("UPDATE identity.users SET display_name = NULL WHERE id = @target", ("target", userId));

    public Task SetAdminAccessAsync(Guid userId, bool hasAdminAccess) =>
        UpdateSingleRowAsync(
            "UPDATE identity.users SET roles = @roles WHERE id = @target",
            ("roles", hasAdminAccess ? new[] { "admin" } : []),
            ("target", userId)
        );

    public Task AddBillingSettingAsync(string name, string value) =>
        UpdateSingleRowAsync("INSERT INTO billing.settings (name, value) VALUES (@name, @value)", ("name", name), ("value", value));

    public Task ChangeBillingSettingAsync(string name, string value) =>
        UpdateSingleRowAsync("UPDATE billing.settings SET value = @value WHERE name = @name", ("name", name), ("value", value));

    public Task RemoveBillingSettingAsync(string name) =>
        UpdateSingleRowAsync("DELETE FROM billing.settings WHERE name = @name", ("name", name));

    // Personal scopes created before the status existed have no such row
    public Task RemoveAccountStatusAsync(Guid personalScopeId) =>
        UpdateSingleRowAsync("DELETE FROM accounts.statuses WHERE id = @target", ("target", personalScopeId));

    // Accounts created before credits existed have no such row
    public Task RemoveCreditBalanceAsync(Guid accountId) =>
        UpdateSingleRowAsync("DELETE FROM billing.balances WHERE account_id = @target", ("target", accountId));

    // After a rollback the table can hold kinds that only the newer version knows
    public Task SetCreditBookingKindsAsync(Guid accountId, string kind, string cause, string actionKind) =>
        UpdateSingleRowAsync(
            """
            UPDATE billing.bookings
            SET kind = @kind, cause = @cause, action_kind = @actionKind, ordering_account_id = account_id
            WHERE account_id = @target
            """,
            ("kind", kind),
            ("cause", cause),
            ("actionKind", actionKind),
            ("target", accountId)
        );

    // Takes the action kind as text, since the entity cannot carry one that only a newer version knows
    public Task AddAiUsageAsync(DateTimeOffset answeredAt, string model, string actionKind, long inputTokens, long outputTokens) =>
        UpdateSingleRowAsync(
            """
            INSERT INTO ai.usages (id, order_id, action_kind, model, input_tokens, output_tokens, answered_at)
            VALUES (gen_random_uuid(), gen_random_uuid(), @actionKind, @model, @inputTokens, @outputTokens, @answeredAt)
            """,
            ("actionKind", actionKind),
            ("model", model),
            ("inputTokens", inputTokens),
            ("outputTokens", outputTokens),
            ("answeredAt", answeredAt)
        );

    public Task AddAiModelPriceAsync(string model, DateOnly validFrom, decimal inputPerMillionTokens, decimal outputPerMillionTokens) =>
        UpdateSingleRowAsync(
            InsertAiModelPrice,
            ("model", model),
            ("validFrom", validFrom),
            ("inputPerMillionTokens", inputPerMillionTokens),
            ("outputPerMillionTokens", outputPerMillionTokens)
        );

    // Takes the action kind and the provider as text, since a newer version can know more of them
    public Task AddAiActionModelAsync(string actionKind, string provider, string model) =>
        UpdateSingleRowAsync(InsertAiActionModel, ("actionKind", actionKind), ("provider", provider), ("model", model));

    // Only a newer version knows another provider
    public Task ChangeProviderOfAiActionModelAsync(string actionKind, string provider) =>
        UpdateSingleRowAsync(
            "UPDATE ai.action_models SET provider = @provider WHERE action_kind = @actionKind",
            ("actionKind", actionKind),
            ("provider", provider)
        );

    // Like a key whose key ring entry was encrypted with a lost certificate
    public Task MakeAiKeyUnreadableAsync(int position) =>
        UpdateSingleRowAsync("UPDATE ai.provider_keys SET protected_key = 'unreadable' WHERE position = @position", ("position", position));

    // Takes any text, also one that the admin endpoint refuses
    public Task SetMinimumAppVersionAsync(string platform, string version) =>
        UpdateSingleRowAsync(
            "UPDATE app.minimum_versions SET version = @version WHERE platform = @platform",
            ("version", version),
            ("platform", platform)
        );

    public Task SetSharedSubscriptionJoinStateAsync(Guid joinId, string state) =>
        UpdateSingleRowAsync(
            "UPDATE billing.shared_subscription_joins SET state = @state WHERE id = @target",
            ("state", state),
            ("target", joinId)
        );

    public async Task FailLastRequestUpdatesAsync()
    {
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(TestContext.Current.CancellationToken);
        await ExecuteAsync(
            connection,
            """
            CREATE FUNCTION identity.fail_last_request_update() RETURNS trigger LANGUAGE plpgsql
            AS $$ BEGIN RAISE EXCEPTION 'The last request update failed on purpose'; END $$
            """
        );
        await ExecuteAsync(
            connection,
            """
            CREATE TRIGGER fail_last_request_update BEFORE UPDATE OF last_request_on ON identity.users
            FOR EACH ROW EXECUTE FUNCTION identity.fail_last_request_update()
            """
        );
    }

    public async Task FailCommitsOfScopeUpdatesAsync()
    {
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(TestContext.Current.CancellationToken);
        await ExecuteAsync(
            connection,
            """
            CREATE FUNCTION sync.fail_scope_update_commit() RETURNS trigger LANGUAGE plpgsql
            AS $$ BEGIN RAISE EXCEPTION 'The commit of a scope update failed on purpose'; END $$
            """
        );
        // Deferred, so the transaction fails only at its commit, after every statement of the unit ran
        await ExecuteAsync(
            connection,
            """
            CREATE CONSTRAINT TRIGGER fail_scope_update_commit AFTER UPDATE ON sync.scopes
            DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION sync.fail_scope_update_commit()
            """
        );
    }

    public async Task StopFailingCommitsOfScopeUpdatesAsync()
    {
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(TestContext.Current.CancellationToken);
        await ExecuteAsync(connection, "DROP TRIGGER fail_scope_update_commit ON sync.scopes");
        await ExecuteAsync(connection, "DROP FUNCTION sync.fail_scope_update_commit()");
    }

    public Task FailWritesOfItemAsync(string name, string sqlState) => FailWritesAsync("shopping.items", "INSERT OR UPDATE", $"NEW.name = '{name}'", sqlState);

    public async Task FailWritesAsync(string table, string operation, string condition, string sqlState)
    {
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(TestContext.Current.CancellationToken);
        await ExecuteAsync(
            connection,
            $"""
            CREATE FUNCTION public.fail_write() RETURNS trigger LANGUAGE plpgsql
            AS $$ BEGIN RAISE EXCEPTION 'The write failed on purpose' USING ERRCODE = '{sqlState}', SCHEMA = TG_TABLE_SCHEMA, TABLE = TG_TABLE_NAME; END $$
            """
        );
        await ExecuteAsync(
            connection,
            $"CREATE TRIGGER fail_write BEFORE {operation} ON {table} FOR EACH ROW WHEN ({condition}) EXECUTE FUNCTION public.fail_write()"
        );
    }

    public async Task StopFailingWritesAsync()
    {
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(TestContext.Current.CancellationToken);
        await ExecuteAsync(connection, "DROP FUNCTION public.fail_write() CASCADE");
    }

    public async Task DropLastRequestColumnAsync()
    {
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(TestContext.Current.CancellationToken);
        await ExecuteAsync(connection, "ALTER TABLE identity.users DROP COLUMN last_request_on");
    }

    public async Task SetMemberRoleAsync(Guid scopeId, Guid memberId, string role)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(cancellationToken);
        await using var transaction = await connection.BeginTransactionAsync(cancellationToken);
        await ExecuteSingleRowAsync(
            connection,
            transaction,
            "UPDATE sync.scopes SET version = version + 1 WHERE id = @scope",
            ("scope", scopeId)
        );
        await ExecuteSingleRowAsync(
            connection,
            transaction,
            "UPDATE sync.member_entries SET role = @role WHERE id = @member AND scope_id = @scope",
            ("role", role),
            ("member", memberId),
            ("scope", scopeId)
        );
        await transaction.CommitAsync(cancellationToken);
    }

    public Task<HeldTransaction> LockScopeRowAsync(Guid scopeId) =>
        HoldAsync("SELECT id FROM sync.scopes WHERE id = @target FOR UPDATE", scopeId);

    public Task<HeldTransaction> LockAccountStatusRowAsync(Guid personalScopeId) =>
        HoldAsync("SELECT id FROM accounts.statuses WHERE id = @target FOR UPDATE", personalScopeId);

    public Task<HeldTransaction> LockScopesTableAsync() => HoldAsync("LOCK TABLE sync.scopes IN SHARE MODE", target: null);

    public Task<HeldTransaction> LockMemberEntriesTableAsync() => HoldAsync("LOCK TABLE sync.member_entries IN SHARE MODE", target: null);

    public Task<HeldTransaction> LockProcessedCommandsTableAsync() =>
        HoldAsync("LOCK TABLE sync.processed_commands IN SHARE MODE", target: null);

    public Task<HeldTransaction> LockSharedSubscriptionRowAsync(Guid payerAccountId) =>
        HoldAsync("SELECT id FROM billing.shared_subscriptions WHERE payer_account_id = @target FOR UPDATE", payerAccountId);

    public Task<HeldTransaction> LockSharedSubscriptionMembersTableAsync() =>
        HoldAsync("LOCK TABLE billing.shared_subscription_members IN SHARE MODE", target: null);

    public Task<HeldTransaction> LockSharedSubscriptionJoinsTableAsync() =>
        HoldAsync("LOCK TABLE billing.shared_subscription_joins IN SHARE MODE", target: null);

    public Task<HeldTransaction> LockSharedSubscriptionJoinRowAsync(Guid joinId) =>
        HoldAsync("SELECT id FROM billing.shared_subscription_joins WHERE id = @target FOR UPDATE", joinId);

    public Task<HeldTransaction> LockScopeOfferRowsAsync(Guid scopeId) =>
        HoldAsync("SELECT scope_id FROM billing.scope_offers WHERE scope_id = @target FOR UPDATE", scopeId);

    public Task<HeldTransaction> LockNotesTableAsync() => HoldAsync("LOCK TABLE synctest.notes IN SHARE MODE", target: null);

    public Task<HeldTransaction> LockDatabaseIdentityTableAsync() =>
        HoldAsync("LOCK TABLE sync.database_identity IN ACCESS EXCLUSIVE MODE", target: null);

    public Task<HeldTransaction> LockBillingSettingsTableAsync() =>
        HoldAsync("LOCK TABLE billing.settings IN ACCESS EXCLUSIVE MODE", target: null);

    public Task<HeldTransaction> LockCreditBalanceAsync(Guid accountId) =>
        HoldAsync("SELECT account_id FROM billing.balances WHERE account_id = @target FOR UPDATE", accountId);

    public Task<HeldTransaction> LockCreditBookingsTableAsync() => HoldAsync("LOCK TABLE billing.bookings IN SHARE MODE", target: null);

    public Task<HeldTransaction> LockCreditBookingsTableAgainstReadsAsync() =>
        HoldAsync("LOCK TABLE billing.bookings IN ACCESS EXCLUSIVE MODE", target: null);

    public Task<HeldTransaction> LockSubscriptionsTableAgainstReadsAsync() =>
        HoldAsync("LOCK TABLE billing.subscriptions IN ACCESS EXCLUSIVE MODE", target: null);

    // Holds back every lock on an account while plain reads pass
    public Task<HeldTransaction> LockUsersTableAsync() => HoldAsync("LOCK TABLE identity.users IN EXCLUSIVE MODE", target: null);

    public Task<HeldTransaction> BeginUserDeletionAsync(Guid userId) =>
        HoldAsync("DELETE FROM identity.users WHERE id = @target RETURNING id", userId);

    public Task<HeldTransaction> BeginUserDeletionMarkerAsync(Guid userId) =>
        HoldAsync("UPDATE identity.users SET deletion_started_at = now() WHERE id = @target RETURNING id", userId);

    public Task<HeldTransaction> BeginBillingSettingInsertAsync(string name, string value) =>
        HoldAsync("INSERT INTO billing.settings (name, value) VALUES (@name, @value)", target: null, ("name", name), ("value", value));

    public Task<HeldTransaction> BeginBillingSettingChangeAsync(string name, string value) =>
        HoldAsync("UPDATE billing.settings SET value = @value WHERE name = @name", target: null, ("name", name), ("value", value));

    public Task<HeldTransaction> BeginAiModelPriceInsertAsync(string model, DateOnly validFrom) =>
        HoldAsync(
            InsertAiModelPrice,
            target: null,
            ("model", model),
            ("validFrom", validFrom),
            ("inputPerMillionTokens", 1m),
            ("outputPerMillionTokens", 1m)
        );

    public Task<HeldTransaction> LockAiModelPriceRowAsync(Guid priceId) =>
        HoldAsync("SELECT id FROM ai.model_prices WHERE id = @target FOR UPDATE", priceId);

    public Task<HeldTransaction> LockAiKeyListsAsync() =>
        HoldAsync("SELECT provider FROM ai.provider_key_lists FOR UPDATE", target: null);

    public Task<HeldTransaction> BeginAiKeyListInsertAsync(string provider) =>
        HoldAsync("INSERT INTO ai.provider_key_lists (provider, version) VALUES (@provider, 1)", target: null, ("provider", provider));

    public Task<HeldTransaction> LockAiActionModelsAsync() => HoldAsync("SELECT action_kind FROM ai.action_models FOR UPDATE", target: null);

    public Task<HeldTransaction> LockAiPauseAsync() => HoldAsync("SELECT is_paused FROM ai.pause FOR UPDATE", target: null);

    public Task<HeldTransaction> LockMinimumAppVersionsAsync() =>
        HoldAsync("SELECT platform FROM app.minimum_versions FOR UPDATE", target: null);

    public Task<HeldTransaction> BeginAiActionModelInsertAsync(string actionKind, string provider, string model) =>
        HoldAsync(InsertAiActionModel, target: null, ("actionKind", actionKind), ("provider", provider), ("model", model));

    public Task<HeldTransaction> BeginLastRequestUpdateAsync(Guid userId, DateOnly lastRequestOn) =>
        HoldAsync("UPDATE identity.users SET last_request_on = @lastRequestOn WHERE id = @target RETURNING id", userId, ("lastRequestOn", lastRequestOn));

    // Looks into every column of every table, so a value cannot hide in one that a test forgot
    public async Task<IReadOnlyList<string>> FindTablesContainingAsync(string text)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(cancellationToken);
        var tables = new List<string>();
        await using (
            var tableCommand = new NpgsqlCommand(
                "SELECT format('%I.%I', schemaname, tablename) FROM pg_tables WHERE schemaname NOT IN ('pg_catalog', 'information_schema')",
                connection
            )
        )
        {
            await using var reader = await tableCommand.ExecuteReaderAsync(cancellationToken);
            while (await reader.ReadAsync(cancellationToken))
            {
                tables.Add(reader.GetString(0));
            }
        }

        var tablesWithText = new List<string>();
        foreach (var table in tables)
        {
            await using var command = new NpgsqlCommand($"SELECT EXISTS (SELECT FROM {table} AS entry WHERE strpos(entry::text, @text) > 0)", connection);
            command.Parameters.AddWithValue("text", text);
            if ((bool)(await command.ExecuteScalarAsync(cancellationToken))!)
            {
                tablesWithText.Add(table);
            }
        }

        return tablesWithText;
    }

    public async Task<long> CountRowsAsync(string table)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(cancellationToken);
        await using var command = new NpgsqlCommand($"SELECT count(*) FROM {table}", connection);
        return (long)(await command.ExecuteScalarAsync(cancellationToken))!;
    }

    public async Task<long> CountOpenTransactionsAsync()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(cancellationToken);
        await using var command = new NpgsqlCommand(
            "SELECT count(*) FROM pg_stat_activity WHERE datname = @database AND pid <> pg_backend_pid() AND xact_start IS NOT NULL",
            connection
        );
        command.Parameters.AddWithValue("database", connectionStringBuilder.Database!);
        return (long)(await command.ExecuteScalarAsync(cancellationToken))!;
    }

    public async Task WaitForLockWaitersAsync(int count)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(cancellationToken);
        await using var command = new NpgsqlCommand(
            "SELECT count(*) FROM pg_stat_activity WHERE datname = @database AND wait_event_type = 'Lock'",
            connection
        );
        command.Parameters.AddWithValue("database", connectionStringBuilder.Database!);
        var start = Stopwatch.GetTimestamp();
        while ((long)(await command.ExecuteScalarAsync(cancellationToken))! < count)
        {
            Assert.True(
                Stopwatch.GetElapsedTime(start) < LockWaiterTimeout,
                $"Fewer than {count} sessions waited for a lock within {LockWaiterTimeout.TotalSeconds} seconds."
            );
            await Task.Delay(LockWaiterPollInterval, cancellationToken);
        }
    }

    public async Task<int> TerminateLiveListenerAsync()
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(cancellationToken);
        await using var command = new NpgsqlCommand(
            """
            SELECT count(*) FILTER (WHERE pg_terminate_backend(pid)) FROM pg_stat_activity
            WHERE datname = @database AND application_name = @application
            """,
            connection
        );
        command.Parameters.AddWithValue("database", connectionStringBuilder.Database!);
        command.Parameters.AddWithValue("application", LiveListenerApplicationName);
        return (int)(long)(await command.ExecuteScalarAsync(cancellationToken))!;
    }

    public async Task<int> CountListeningLiveListenersAsync()
    {
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(TestContext.Current.CancellationToken);
        return await CountListeningLiveListenersAsync(connection);
    }

    public async Task WaitForListeningLiveListenersAsync(int count)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(cancellationToken);
        var start = Stopwatch.GetTimestamp();
        while (await CountListeningLiveListenersAsync(connection) < count)
        {
            Assert.True(
                Stopwatch.GetElapsedTime(start) < LiveListenerTimeout,
                $"Fewer than {count} live listeners listened within {LiveListenerTimeout.TotalSeconds} seconds."
            );
            await Task.Delay(LockWaiterPollInterval, cancellationToken);
        }
    }

    private async Task<int> CountListeningLiveListenersAsync(NpgsqlConnection connection)
    {
        await using var command = new NpgsqlCommand(ListeningLiveListenersQuery, connection);
        command.Parameters.AddWithValue("database", connectionStringBuilder.Database!);
        command.Parameters.AddWithValue("application", LiveListenerApplicationName);
        return (int)(long)(await command.ExecuteScalarAsync(TestContext.Current.CancellationToken))!;
    }

    private static async Task ExecuteSingleRowAsync(
        NpgsqlConnection connection,
        NpgsqlTransaction? transaction,
        string sql,
        params (string Name, object Value)[] parameters
    )
    {
        await using var command = new NpgsqlCommand(sql, connection, transaction);
        foreach (var (name, value) in parameters)
        {
            command.Parameters.AddWithValue(name, value);
        }

        Assert.Equal(1, await command.ExecuteNonQueryAsync(TestContext.Current.CancellationToken));
    }

    // Database names cannot be parameters; SyncSimulationControlApp admits only snapshot names of [a-z0-9_]
    private string GetSnapshotDatabase(string snapshotName) => $"{connectionStringBuilder.Database}_{snapshotName}";

    private static async Task ExecuteAsync(NpgsqlConnection connection, string sql, params (string Name, object Value)[] parameters)
    {
        await using var command = new NpgsqlCommand(sql, connection);
        foreach (var (name, value) in parameters)
        {
            command.Parameters.AddWithValue(name, value);
        }

        await command.ExecuteNonQueryAsync(TestContext.Current.CancellationToken);
    }

    private async Task UpdateSingleRowAsync(string sql, params (string Name, object Value)[] parameters)
    {
        await using var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        await connection.OpenAsync(TestContext.Current.CancellationToken);
        await ExecuteSingleRowAsync(connection, transaction: null, sql, parameters);
    }

    private async Task<HeldTransaction> HoldAsync(string sql, Guid? target, params (string Name, object Value)[] parameters)
    {
        var cancellationToken = TestContext.Current.CancellationToken;
        var connection = new NpgsqlConnection(connectionStringBuilder.ConnectionString);
        try
        {
            await connection.OpenAsync(cancellationToken);
            var transaction = await connection.BeginTransactionAsync(cancellationToken);
            await using var command = new NpgsqlCommand(sql, connection, transaction);
            foreach (var (name, value) in parameters)
            {
                command.Parameters.AddWithValue(name, value);
            }

            if (target is { } targetId)
            {
                command.Parameters.AddWithValue("target", targetId);
                Assert.NotNull(await command.ExecuteScalarAsync(cancellationToken));
            }
            else
            {
                await command.ExecuteNonQueryAsync(cancellationToken);
            }

            return new HeldTransaction(connection, transaction);
        }
        catch
        {
            await connection.DisposeAsync();
            throw;
        }
    }
}
