using System;
using Microsoft.EntityFrameworkCore.Migrations;
using Npgsql.EntityFrameworkCore.PostgreSQL.Metadata;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class InitialCreate : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.EnsureSchema(
                name: "billing");

            migrationBuilder.EnsureSchema(
                name: "shopping");

            migrationBuilder.EnsureSchema(
                name: "sync");

            migrationBuilder.EnsureSchema(
                name: "identity");

            migrationBuilder.EnsureSchema(
                name: "ai");

            migrationBuilder.EnsureSchema(
                name: "products");

            migrationBuilder.EnsureSchema(
                name: "accounts");

            migrationBuilder.AlterDatabase()
                .Annotation("Npgsql:PostgresExtension:pg_trgm", ",,");

            migrationBuilder.CreateTable(
                name: "cleanup_lease",
                schema: "sync",
                columns: table => new
                {
                    singleton = table.Column<bool>(type: "boolean", nullable: false),
                    holder = table.Column<Guid>(type: "uuid", nullable: true),
                    expires_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_cleanup_lease", x => x.singleton);
                    table.CheckConstraint("ck_cleanup_lease_singleton", "singleton");
                });

            migrationBuilder.CreateTable(
                name: "database_identity",
                schema: "sync",
                columns: table => new
                {
                    singleton = table.Column<bool>(type: "boolean", nullable: false),
                    value = table.Column<Guid>(type: "uuid", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_database_identity", x => x.singleton);
                    table.CheckConstraint("ck_database_identity_singleton", "singleton");
                });

            migrationBuilder.CreateTable(
                name: "deleted_users",
                schema: "identity",
                columns: table => new
                {
                    id = table.Column<long>(type: "bigint", nullable: false)
                        .Annotation("Npgsql:ValueGenerationStrategy", NpgsqlValueGenerationStrategy.IdentityByDefaultColumn),
                    auth_user_id = table.Column<string>(type: "text", nullable: false),
                    deleted_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_deleted_users", x => x.id);
                });

            migrationBuilder.CreateTable(
                name: "model_prices",
                schema: "ai",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    model = table.Column<string>(type: "text", nullable: false),
                    valid_from = table.Column<DateOnly>(type: "date", nullable: false),
                    input_per_million_tokens = table.Column<decimal>(type: "numeric(12,6)", precision: 12, scale: 6, nullable: false),
                    output_per_million_tokens = table.Column<decimal>(type: "numeric(12,6)", precision: 12, scale: 6, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_model_prices", x => x.id);
                    table.CheckConstraint("ck_model_prices_amounts", "input_per_million_tokens >= 0 AND output_per_million_tokens >= 0");
                });

            migrationBuilder.CreateTable(
                name: "product_import_runs",
                schema: "products",
                columns: table => new
                {
                    id = table.Column<long>(type: "bigint", nullable: false)
                        .Annotation("Npgsql:ValueGenerationStrategy", NpgsqlValueGenerationStrategy.IdentityByDefaultColumn),
                    started_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    finished_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    status = table.Column<string>(type: "text", nullable: false),
                    peak_memory_bytes = table.Column<long>(type: "bigint", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_product_import_runs", x => x.id);
                });

            migrationBuilder.CreateTable(
                name: "products",
                schema: "products",
                columns: table => new
                {
                    code = table.Column<string>(type: "text", nullable: false),
                    name = table.Column<string>(type: "text", nullable: false),
                    brand = table.Column<string>(type: "text", nullable: true),
                    generic_name = table.Column<string>(type: "text", nullable: true),
                    is_per_hundred_milliliters = table.Column<bool>(type: "boolean", nullable: false),
                    energy_kilojoules = table.Column<double>(type: "double precision", nullable: true),
                    energy_kilojoules_is_estimated = table.Column<bool>(type: "boolean", nullable: false),
                    energy_kilocalories = table.Column<double>(type: "double precision", nullable: true),
                    energy_kilocalories_is_estimated = table.Column<bool>(type: "boolean", nullable: false),
                    fat = table.Column<double>(type: "double precision", nullable: true),
                    fat_is_estimated = table.Column<bool>(type: "boolean", nullable: false),
                    saturated_fat = table.Column<double>(type: "double precision", nullable: true),
                    saturated_fat_is_estimated = table.Column<bool>(type: "boolean", nullable: false),
                    carbohydrates = table.Column<double>(type: "double precision", nullable: true),
                    carbohydrates_is_estimated = table.Column<bool>(type: "boolean", nullable: false),
                    sugars = table.Column<double>(type: "double precision", nullable: true),
                    sugars_is_estimated = table.Column<bool>(type: "boolean", nullable: false),
                    added_sugars = table.Column<double>(type: "double precision", nullable: true),
                    added_sugars_is_estimated = table.Column<bool>(type: "boolean", nullable: false),
                    proteins = table.Column<double>(type: "double precision", nullable: true),
                    proteins_is_estimated = table.Column<bool>(type: "boolean", nullable: false),
                    popularity_key = table.Column<double>(type: "double precision", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_products", x => x.code);
                });

            migrationBuilder.CreateTable(
                name: "revenuecat_deletions",
                schema: "billing",
                columns: table => new
                {
                    account_id = table.Column<Guid>(type: "uuid", nullable: false),
                    deleted_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_revenuecat_deletions", x => x.account_id);
                });

            migrationBuilder.CreateTable(
                name: "revenuecat_events",
                schema: "billing",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    event_id = table.Column<string>(type: "text", nullable: true),
                    body = table.Column<byte[]>(type: "bytea", nullable: true),
                    received_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    next_attempt_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_revenuecat_events", x => x.id);
                });

            migrationBuilder.CreateTable(
                name: "revenuecat_reconciliation",
                schema: "billing",
                columns: table => new
                {
                    singleton = table.Column<bool>(type: "boolean", nullable: false),
                    next_run_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_revenuecat_reconciliation", x => x.singleton);
                    table.CheckConstraint("ck_revenuecat_reconciliation_singleton", "singleton");
                });

            migrationBuilder.CreateTable(
                name: "settings",
                schema: "billing",
                columns: table => new
                {
                    name = table.Column<string>(type: "text", nullable: false),
                    value = table.Column<string>(type: "text", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_settings", x => x.name);
                });

            migrationBuilder.CreateTable(
                name: "usages",
                schema: "ai",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    order_id = table.Column<Guid>(type: "uuid", nullable: false),
                    action_kind = table.Column<string>(type: "text", nullable: false),
                    model = table.Column<string>(type: "text", nullable: false),
                    input_tokens = table.Column<long>(type: "bigint", nullable: false),
                    output_tokens = table.Column<long>(type: "bigint", nullable: false),
                    answered_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_usages", x => x.id);
                });

            migrationBuilder.CreateTable(
                name: "users",
                schema: "identity",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    auth_user_id = table.Column<string>(type: "text", nullable: false),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    deletion_started_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    last_request_on = table.Column<DateOnly>(type: "date", nullable: true),
                    display_name = table.Column<string>(type: "text", nullable: true),
                    display_name_confirmed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    display_name_changed_on = table.Column<DateOnly>(type: "date", nullable: true),
                    display_name_change_count = table.Column<int>(type: "integer", nullable: true),
                    roles = table.Column<string[]>(type: "text[]", nullable: false, defaultValueSql: "'{}'")
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_users", x => x.id);
                    table.CheckConstraint("ck_users_roles", "roles <@ ARRAY['admin']::text[]");
                });

            migrationBuilder.CreateTable(
                name: "balances",
                schema: "billing",
                columns: table => new
                {
                    account_id = table.Column<Guid>(type: "uuid", nullable: false),
                    is_refund_locked = table.Column<bool>(type: "boolean", nullable: false, defaultValue: false),
                    depleted_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    access_change_id = table.Column<Guid>(type: "uuid", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_balances", x => x.account_id);
                    table.ForeignKey(
                        name: "fk_balances_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "departures",
                schema: "sync",
                columns: table => new
                {
                    account_id = table.Column<Guid>(type: "uuid", nullable: false),
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_departures", x => new { x.account_id, x.scope_id });
                    table.ForeignKey(
                        name: "fk_departures_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "model_price_changes",
                schema: "ai",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    model = table.Column<string>(type: "text", nullable: false),
                    account_id = table.Column<Guid>(type: "uuid", nullable: true),
                    changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    old_valid_from = table.Column<DateOnly>(type: "date", nullable: true),
                    old_input_per_million_tokens = table.Column<decimal>(type: "numeric(12,6)", precision: 12, scale: 6, nullable: true),
                    old_output_per_million_tokens = table.Column<decimal>(type: "numeric(12,6)", precision: 12, scale: 6, nullable: true),
                    new_valid_from = table.Column<DateOnly>(type: "date", nullable: true),
                    new_input_per_million_tokens = table.Column<decimal>(type: "numeric(12,6)", precision: 12, scale: 6, nullable: true),
                    new_output_per_million_tokens = table.Column<decimal>(type: "numeric(12,6)", precision: 12, scale: 6, nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_model_price_changes", x => x.id);
                    table.ForeignKey(
                        name: "fk_model_price_changes_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.SetNull);
                });

            migrationBuilder.CreateTable(
                name: "processed_commands",
                schema: "sync",
                columns: table => new
                {
                    account_id = table.Column<Guid>(type: "uuid", nullable: false),
                    command_id = table.Column<Guid>(type: "uuid", nullable: false),
                    kind = table.Column<string>(type: "text", nullable: false),
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false),
                    data_type = table.Column<string>(type: "text", nullable: false),
                    record_id = table.Column<Guid>(type: "uuid", nullable: false),
                    processed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    retain_from = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    status = table.Column<string>(type: "text", nullable: true),
                    reason = table.Column<string>(type: "text", nullable: true),
                    cause = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_processed_commands", x => new { x.account_id, x.command_id });
                    table.ForeignKey(
                        name: "fk_processed_commands_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "scopes",
                schema: "sync",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    kind = table.Column<string>(type: "text", nullable: false),
                    owner_account_id = table.Column<Guid>(type: "uuid", nullable: false),
                    version = table.Column<long>(type: "bigint", nullable: false),
                    epoch = table.Column<int>(type: "integer", nullable: false),
                    tombstone_floor = table.Column<long>(type: "bigint", nullable: false),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_scopes", x => x.id);
                    table.ForeignKey(
                        name: "fk_scopes_users_owner_account_id",
                        column: x => x.owner_account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "setting_changes",
                schema: "billing",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    setting_name = table.Column<string>(type: "text", nullable: false),
                    account_id = table.Column<Guid>(type: "uuid", nullable: true),
                    changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    old_value = table.Column<string>(type: "text", nullable: true),
                    new_value = table.Column<string>(type: "text", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_setting_changes", x => x.id);
                    table.ForeignKey(
                        name: "fk_setting_changes_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.SetNull);
                });

            migrationBuilder.CreateTable(
                name: "shared_subscriptions",
                schema: "billing",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    payer_account_id = table.Column<Guid>(type: "uuid", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_shared_subscriptions", x => x.id);
                    table.ForeignKey(
                        name: "fk_shared_subscriptions_users_payer_account_id",
                        column: x => x.payer_account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "bookings",
                schema: "billing",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    account_id = table.Column<Guid>(type: "uuid", nullable: false),
                    operation_id = table.Column<string>(type: "text", nullable: false),
                    kind = table.Column<string>(type: "text", nullable: false),
                    cause = table.Column<string>(type: "text", nullable: true),
                    action_kind = table.Column<string>(type: "text", nullable: true),
                    ordering_account_id = table.Column<Guid>(type: "uuid", nullable: true),
                    amount = table.Column<int>(type: "integer", nullable: false),
                    booked_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_bookings", x => x.id);
                    table.ForeignKey(
                        name: "fk_bookings_balances_account_id",
                        column: x => x.account_id,
                        principalSchema: "billing",
                        principalTable: "balances",
                        principalColumn: "account_id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_bookings_balances_ordering_account_id",
                        column: x => x.ordering_account_id,
                        principalSchema: "billing",
                        principalTable: "balances",
                        principalColumn: "account_id",
                        onDelete: ReferentialAction.SetNull);
                });

            migrationBuilder.CreateTable(
                name: "item_refinements",
                schema: "ai",
                columns: table => new
                {
                    item_id = table.Column<Guid>(type: "uuid", nullable: false),
                    order_id = table.Column<Guid>(type: "uuid", nullable: false),
                    account_id = table.Column<Guid>(type: "uuid", nullable: true),
                    checked_changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    next_attempt_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    failed_attempts = table.Column<int>(type: "integer", nullable: false),
                    articles = table.Column<string>(type: "jsonb", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_item_refinements", x => x.item_id);
                    table.ForeignKey(
                        name: "fk_item_refinements_balances_account_id",
                        column: x => x.account_id,
                        principalSchema: "billing",
                        principalTable: "balances",
                        principalColumn: "account_id",
                        onDelete: ReferentialAction.SetNull);
                });

            migrationBuilder.CreateTable(
                name: "lots",
                schema: "billing",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    account_id = table.Column<Guid>(type: "uuid", nullable: false),
                    kind = table.Column<string>(type: "text", nullable: false),
                    amount = table.Column<int>(type: "integer", nullable: false),
                    subscription_id = table.Column<string>(type: "text", nullable: true),
                    period_starts_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    remaining = table.Column<int>(type: "integer", nullable: false),
                    expires_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    expired_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_lots", x => x.id);
                    table.CheckConstraint("ck_lots_amount", "amount > 0");
                    table.CheckConstraint("ck_lots_period", "(subscription_id IS NULL) = (period_starts_at IS NULL)");
                    table.ForeignKey(
                        name: "fk_lots_balances_account_id",
                        column: x => x.account_id,
                        principalSchema: "billing",
                        principalTable: "balances",
                        principalColumn: "account_id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "subscriptions",
                schema: "billing",
                columns: table => new
                {
                    account_id = table.Column<Guid>(type: "uuid", nullable: false),
                    id = table.Column<string>(type: "text", nullable: false),
                    product_id = table.Column<string>(type: "text", nullable: true),
                    environment = table.Column<string>(type: "text", nullable: false),
                    status = table.Column<string>(type: "text", nullable: true),
                    gives_access = table.Column<bool>(type: "boolean", nullable: false),
                    auto_renewal_status = table.Column<string>(type: "text", nullable: true),
                    period_starts_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    period_ends_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    paid_period_starts_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    paid_period_ends_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    refunded_period_starts_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    active_until = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    management_url = table.Column<string>(type: "text", nullable: true),
                    fetched_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_subscriptions", x => new { x.account_id, x.id });
                    table.ForeignKey(
                        name: "fk_subscriptions_balances_account_id",
                        column: x => x.account_id,
                        principalSchema: "billing",
                        principalTable: "balances",
                        principalColumn: "account_id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "category_orders",
                schema: "shopping",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    categories = table.Column<string[]>(type: "text[]", nullable: false),
                    categories_changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false),
                    version = table.Column<long>(type: "bigint", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_category_orders", x => x.id);
                    table.CheckConstraint("ck_category_orders_scope_id", "scope_id = id");
                    table.ForeignKey(
                        name: "fk_category_orders_scopes_scope_id",
                        column: x => x.scope_id,
                        principalSchema: "sync",
                        principalTable: "scopes",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "invitations",
                schema: "sync",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false),
                    secret_hash = table.Column<byte[]>(type: "bytea", nullable: false),
                    expires_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    ended_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_invitations", x => x.id);
                    table.ForeignKey(
                        name: "fk_invitations_scopes_scope_id",
                        column: x => x.scope_id,
                        principalSchema: "sync",
                        principalTable: "scopes",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "lists",
                schema: "shopping",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    name = table.Column<string>(type: "text", nullable: false),
                    name_changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false),
                    version = table.Column<long>(type: "bigint", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_lists", x => x.id);
                    table.CheckConstraint("ck_lists_scope_id", "scope_id = id");
                    table.ForeignKey(
                        name: "fk_lists_scopes_scope_id",
                        column: x => x.scope_id,
                        principalSchema: "sync",
                        principalTable: "scopes",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "member_entries",
                schema: "sync",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false),
                    account_id = table.Column<Guid>(type: "uuid", nullable: true),
                    name = table.Column<string>(type: "text", nullable: false),
                    role = table.Column<string>(type: "text", nullable: false),
                    state = table.Column<string>(type: "text", nullable: false),
                    ownership_offered_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_member_entries", x => x.id);
                    table.CheckConstraint("ck_member_entries_ownership_offer", "ownership_offered_at IS NULL OR (state = 'active' AND role = 'member')");
                    table.ForeignKey(
                        name: "fk_member_entries_scopes_scope_id",
                        column: x => x.scope_id,
                        principalSchema: "sync",
                        principalTable: "scopes",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_member_entries_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.SetNull);
                });

            migrationBuilder.CreateTable(
                name: "profiles",
                schema: "accounts",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    display_name = table.Column<string>(type: "text", nullable: false),
                    display_name_confirmed = table.Column<bool>(type: "boolean", nullable: false),
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false),
                    version = table.Column<long>(type: "bigint", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_profiles", x => x.id);
                    table.CheckConstraint("ck_profiles_scope_id", "scope_id = id");
                    table.ForeignKey(
                        name: "fk_profiles_scopes_scope_id",
                        column: x => x.scope_id,
                        principalSchema: "sync",
                        principalTable: "scopes",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "settings",
                schema: "accounts",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    language = table.Column<string>(type: "text", nullable: true),
                    language_changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    send_error_reports = table.Column<bool>(type: "boolean", nullable: true),
                    send_error_reports_changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false),
                    version = table.Column<long>(type: "bigint", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_settings", x => x.id);
                    table.CheckConstraint("ck_settings_scope_id", "scope_id = id");
                    table.ForeignKey(
                        name: "fk_settings_scopes_scope_id",
                        column: x => x.scope_id,
                        principalSchema: "sync",
                        principalTable: "scopes",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "statuses",
                schema: "accounts",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    may_write = table.Column<bool>(type: "boolean", nullable: false),
                    may_share = table.Column<bool>(type: "boolean", nullable: false),
                    may_take_over_ownership = table.Column<bool>(type: "boolean", nullable: false),
                    reason = table.Column<string>(type: "text", nullable: false),
                    is_refund_locked = table.Column<bool>(type: "boolean", nullable: false),
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false),
                    version = table.Column<long>(type: "bigint", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_statuses", x => x.id);
                    table.CheckConstraint("ck_statuses_scope_id", "scope_id = id");
                    table.ForeignKey(
                        name: "fk_statuses_scopes_scope_id",
                        column: x => x.scope_id,
                        principalSchema: "sync",
                        principalTable: "scopes",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "tombstones",
                schema: "sync",
                columns: table => new
                {
                    data_type = table.Column<string>(type: "text", nullable: false),
                    record_id = table.Column<Guid>(type: "uuid", nullable: false),
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false),
                    version = table.Column<long>(type: "bigint", nullable: false),
                    deleted_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_tombstones", x => new { x.data_type, x.record_id });
                    table.ForeignKey(
                        name: "fk_tombstones_scopes_scope_id",
                        column: x => x.scope_id,
                        principalSchema: "sync",
                        principalTable: "scopes",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "shared_subscription_invitations",
                schema: "billing",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    shared_subscription_id = table.Column<Guid>(type: "uuid", nullable: false),
                    secret_hash = table.Column<byte[]>(type: "bytea", nullable: false),
                    expires_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    is_revoked = table.Column<bool>(type: "boolean", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_shared_subscription_invitations", x => x.id);
                    table.ForeignKey(
                        name: "fk_shared_subscription_invitations_shared_subscriptions",
                        column: x => x.shared_subscription_id,
                        principalSchema: "billing",
                        principalTable: "shared_subscriptions",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "shared_subscription_joins",
                schema: "billing",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    shared_subscription_id = table.Column<Guid>(type: "uuid", nullable: true),
                    account_id = table.Column<Guid>(type: "uuid", nullable: false),
                    state = table.Column<string>(type: "text", nullable: false),
                    ends_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_shared_subscription_joins", x => x.id);
                    table.ForeignKey(
                        name: "fk_shared_subscription_joins_shared_subscriptions",
                        column: x => x.shared_subscription_id,
                        principalSchema: "billing",
                        principalTable: "shared_subscriptions",
                        principalColumn: "id",
                        onDelete: ReferentialAction.SetNull);
                    table.ForeignKey(
                        name: "fk_shared_subscription_joins_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "shared_subscription_members",
                schema: "billing",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    shared_subscription_id = table.Column<Guid>(type: "uuid", nullable: false),
                    account_id = table.Column<Guid>(type: "uuid", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_shared_subscription_members", x => x.id);
                    table.ForeignKey(
                        name: "fk_shared_subscription_members_shared_subscriptions",
                        column: x => x.shared_subscription_id,
                        principalSchema: "billing",
                        principalTable: "shared_subscriptions",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_shared_subscription_members_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "corrections",
                schema: "billing",
                columns: table => new
                {
                    booking_id = table.Column<Guid>(type: "uuid", nullable: false),
                    reason = table.Column<string>(type: "text", nullable: false),
                    author_account_id = table.Column<Guid>(type: "uuid", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_corrections", x => x.booking_id);
                    table.ForeignKey(
                        name: "fk_corrections_balances_author_account_id",
                        column: x => x.author_account_id,
                        principalSchema: "billing",
                        principalTable: "balances",
                        principalColumn: "account_id",
                        onDelete: ReferentialAction.SetNull);
                    table.ForeignKey(
                        name: "fk_corrections_bookings_booking_id",
                        column: x => x.booking_id,
                        principalSchema: "billing",
                        principalTable: "bookings",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "booking_lots",
                schema: "billing",
                columns: table => new
                {
                    booking_id = table.Column<Guid>(type: "uuid", nullable: false),
                    lot_id = table.Column<Guid>(type: "uuid", nullable: false),
                    amount = table.Column<int>(type: "integer", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_booking_lots", x => new { x.booking_id, x.lot_id });
                    table.ForeignKey(
                        name: "fk_booking_lots_bookings_booking_id",
                        column: x => x.booking_id,
                        principalSchema: "billing",
                        principalTable: "bookings",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_booking_lots_lots_lot_id",
                        column: x => x.lot_id,
                        principalSchema: "billing",
                        principalTable: "lots",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "items",
                schema: "shopping",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    name = table.Column<string>(type: "text", nullable: false),
                    name_changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    quantity = table.Column<decimal>(type: "numeric(12,3)", precision: 12, scale: 3, nullable: true),
                    unit = table.Column<string>(type: "text", nullable: true),
                    amount_changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    category = table.Column<string>(type: "text", nullable: false),
                    category_changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    @checked = table.Column<bool>(name: "checked", type: "boolean", nullable: false),
                    checked_changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    language = table.Column<string>(type: "text", nullable: false),
                    free_text = table.Column<bool>(type: "boolean", nullable: false),
                    created_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    changed_by_member_id = table.Column<Guid>(type: "uuid", nullable: true),
                    created_by_member_id = table.Column<Guid>(type: "uuid", nullable: true),
                    ai_pending = table.Column<bool>(type: "boolean", nullable: false),
                    checked_arrived_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    free_text_arrived_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: true),
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false),
                    version = table.Column<long>(type: "bigint", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_items", x => x.id);
                    table.ForeignKey(
                        name: "fk_items_member_entries_changed_by_member_id",
                        column: x => x.changed_by_member_id,
                        principalSchema: "sync",
                        principalTable: "member_entries",
                        principalColumn: "id");
                    table.ForeignKey(
                        name: "fk_items_member_entries_created_by_member_id",
                        column: x => x.created_by_member_id,
                        principalSchema: "sync",
                        principalTable: "member_entries",
                        principalColumn: "id");
                    table.ForeignKey(
                        name: "fk_items_scopes_scope_id",
                        column: x => x.scope_id,
                        principalSchema: "sync",
                        principalTable: "scopes",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "scope_offers",
                schema: "billing",
                columns: table => new
                {
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false),
                    recipient_member_id = table.Column<Guid>(type: "uuid", nullable: false),
                    sender_member_id = table.Column<Guid>(type: "uuid", nullable: false),
                    expires_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    answer = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_scope_offers", x => new { x.scope_id, x.recipient_member_id });
                    table.ForeignKey(
                        name: "fk_scope_offers_scopes_scope_id",
                        column: x => x.scope_id,
                        principalSchema: "sync",
                        principalTable: "scopes",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_scope_offers_shared_subscription_members_recipient",
                        column: x => x.recipient_member_id,
                        principalSchema: "billing",
                        principalTable: "shared_subscription_members",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_scope_offers_shared_subscription_members_sender",
                        column: x => x.sender_member_id,
                        principalSchema: "billing",
                        principalTable: "shared_subscription_members",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.InsertData(
                schema: "sync",
                table: "cleanup_lease",
                columns: new[] { "singleton", "expires_at", "holder" },
                values: new object[] { true, null, null });

            migrationBuilder.InsertData(
                schema: "sync",
                table: "database_identity",
                columns: new[] { "singleton", "value" },
                values: new object[] { true, new Guid("3643d4ef-a971-42c0-be19-cc2c3180dc55") });

            migrationBuilder.InsertData(
                schema: "billing",
                table: "revenuecat_reconciliation",
                columns: new[] { "singleton", "next_run_at" },
                values: new object[] { true, new DateTimeOffset(new DateTime(1970, 1, 1, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)) });

            migrationBuilder.CreateIndex(
                name: "ix_balances_access_change_id",
                schema: "billing",
                table: "balances",
                column: "access_change_id",
                filter: "access_change_id IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "ix_booking_lots_lot_id",
                schema: "billing",
                table: "booking_lots",
                column: "lot_id");

            migrationBuilder.CreateIndex(
                name: "ix_bookings_account_id_booked_at_id",
                schema: "billing",
                table: "bookings",
                columns: new[] { "account_id", "booked_at", "id" });

            migrationBuilder.CreateIndex(
                name: "ix_bookings_ordering_account_id",
                schema: "billing",
                table: "bookings",
                column: "ordering_account_id");

            migrationBuilder.CreateIndex(
                name: "ux_bookings_account_id_operation_id",
                schema: "billing",
                table: "bookings",
                columns: new[] { "account_id", "operation_id" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_category_orders_scope_id_version",
                schema: "shopping",
                table: "category_orders",
                columns: new[] { "scope_id", "version" });

            migrationBuilder.CreateIndex(
                name: "ix_corrections_author_account_id",
                schema: "billing",
                table: "corrections",
                column: "author_account_id");

            migrationBuilder.CreateIndex(
                name: "ix_deleted_users_auth_user_id",
                schema: "identity",
                table: "deleted_users",
                column: "auth_user_id");

            migrationBuilder.CreateIndex(
                name: "ix_invitations_expires_at",
                schema: "sync",
                table: "invitations",
                column: "expires_at");

            migrationBuilder.CreateIndex(
                name: "ix_invitations_scope_id_expires_at",
                schema: "sync",
                table: "invitations",
                columns: new[] { "scope_id", "expires_at" });

            migrationBuilder.CreateIndex(
                name: "ux_invitations_secret_hash",
                schema: "sync",
                table: "invitations",
                column: "secret_hash",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_item_refinements_account_id",
                schema: "ai",
                table: "item_refinements",
                column: "account_id");

            migrationBuilder.CreateIndex(
                name: "ix_items_changed_by_member_id",
                schema: "shopping",
                table: "items",
                column: "changed_by_member_id",
                filter: "changed_by_member_id IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "ix_items_checked_arrived_at",
                schema: "shopping",
                table: "items",
                column: "checked_arrived_at",
                filter: "checked_arrived_at IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "ix_items_created_by_member_id",
                schema: "shopping",
                table: "items",
                column: "created_by_member_id",
                filter: "created_by_member_id IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "ix_items_free_text_arrived_at",
                schema: "shopping",
                table: "items",
                column: "free_text_arrived_at",
                filter: "ai_pending AND NOT checked");

            migrationBuilder.CreateIndex(
                name: "ix_items_scope_id_version",
                schema: "shopping",
                table: "items",
                columns: new[] { "scope_id", "version" });

            migrationBuilder.CreateIndex(
                name: "ix_lists_scope_id_version",
                schema: "shopping",
                table: "lists",
                columns: new[] { "scope_id", "version" });

            migrationBuilder.CreateIndex(
                name: "ix_lots_account_id",
                schema: "billing",
                table: "lots",
                column: "account_id");

            migrationBuilder.CreateIndex(
                name: "ux_lots_subscription_id_period_starts_at",
                schema: "billing",
                table: "lots",
                columns: new[] { "subscription_id", "period_starts_at" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_member_entries_account_id",
                schema: "sync",
                table: "member_entries",
                column: "account_id");

            migrationBuilder.CreateIndex(
                name: "ix_member_entries_scope_id_former",
                schema: "sync",
                table: "member_entries",
                column: "scope_id",
                filter: "state = 'former'");

            migrationBuilder.CreateIndex(
                name: "ux_member_entries_scope_id_account_id",
                schema: "sync",
                table: "member_entries",
                columns: new[] { "scope_id", "account_id" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ux_member_entries_scope_id_owner",
                schema: "sync",
                table: "member_entries",
                column: "scope_id",
                unique: true,
                filter: "role = 'owner'");

            migrationBuilder.CreateIndex(
                name: "ux_member_entries_scope_id_ownership_offer",
                schema: "sync",
                table: "member_entries",
                column: "scope_id",
                unique: true,
                filter: "ownership_offered_at IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "ix_model_price_changes_account_id",
                schema: "ai",
                table: "model_price_changes",
                column: "account_id");

            migrationBuilder.CreateIndex(
                name: "ux_model_prices_model_valid_from",
                schema: "ai",
                table: "model_prices",
                columns: new[] { "model", "valid_from" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_processed_commands_retain_from",
                schema: "sync",
                table: "processed_commands",
                column: "retain_from");

            migrationBuilder.CreateIndex(
                name: "ix_processed_commands_root_deletes",
                schema: "sync",
                table: "processed_commands",
                columns: new[] { "account_id", "scope_id" },
                filter: "kind = 'delete' AND status = 'applied' AND record_id = scope_id");

            migrationBuilder.CreateIndex(
                name: "ix_products_brand_trigram",
                schema: "products",
                table: "products",
                column: "brand")
                .Annotation("Npgsql:IndexMethod", "gin")
                .Annotation("Npgsql:IndexOperators", new[] { "gin_trgm_ops" });

            migrationBuilder.CreateIndex(
                name: "ix_products_name_trigram",
                schema: "products",
                table: "products",
                column: "name")
                .Annotation("Npgsql:IndexMethod", "gin")
                .Annotation("Npgsql:IndexOperators", new[] { "gin_trgm_ops" });

            migrationBuilder.CreateIndex(
                name: "ix_profiles_scope_id_version",
                schema: "accounts",
                table: "profiles",
                columns: new[] { "scope_id", "version" });

            migrationBuilder.CreateIndex(
                name: "ux_revenuecat_events_event_id",
                schema: "billing",
                table: "revenuecat_events",
                column: "event_id",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_scope_offers_recipient_member_id",
                schema: "billing",
                table: "scope_offers",
                column: "recipient_member_id");

            migrationBuilder.CreateIndex(
                name: "ix_scope_offers_sender_member_id",
                schema: "billing",
                table: "scope_offers",
                column: "sender_member_id");

            migrationBuilder.CreateIndex(
                name: "ix_scopes_owner_account_id_kind",
                schema: "sync",
                table: "scopes",
                columns: new[] { "owner_account_id", "kind" });

            migrationBuilder.CreateIndex(
                name: "ux_scopes_owner_account_id_personal",
                schema: "sync",
                table: "scopes",
                column: "owner_account_id",
                unique: true,
                filter: "kind = 'personal'");

            migrationBuilder.CreateIndex(
                name: "ix_setting_changes_account_id",
                schema: "billing",
                table: "setting_changes",
                column: "account_id");

            migrationBuilder.CreateIndex(
                name: "ix_setting_changes_setting_name_changed_at",
                schema: "billing",
                table: "setting_changes",
                columns: new[] { "setting_name", "changed_at" });

            migrationBuilder.CreateIndex(
                name: "ix_settings_scope_id_version",
                schema: "accounts",
                table: "settings",
                columns: new[] { "scope_id", "version" });

            migrationBuilder.CreateIndex(
                name: "ix_shared_subscription_invitations_shared_subscription_id",
                schema: "billing",
                table: "shared_subscription_invitations",
                column: "shared_subscription_id");

            migrationBuilder.CreateIndex(
                name: "ux_shared_subscription_invitations_secret_hash",
                schema: "billing",
                table: "shared_subscription_invitations",
                column: "secret_hash",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_shared_subscription_joins_account_id",
                schema: "billing",
                table: "shared_subscription_joins",
                column: "account_id");

            migrationBuilder.CreateIndex(
                name: "ux_shared_subscription_joins_shared_subscription_id_account_id",
                schema: "billing",
                table: "shared_subscription_joins",
                columns: new[] { "shared_subscription_id", "account_id" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_shared_subscription_members_shared_subscription_id",
                schema: "billing",
                table: "shared_subscription_members",
                column: "shared_subscription_id");

            migrationBuilder.CreateIndex(
                name: "ux_shared_subscription_members_account_id",
                schema: "billing",
                table: "shared_subscription_members",
                column: "account_id",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ux_shared_subscriptions_payer_account_id",
                schema: "billing",
                table: "shared_subscriptions",
                column: "payer_account_id",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_statuses_scope_id_version",
                schema: "accounts",
                table: "statuses",
                columns: new[] { "scope_id", "version" });

            migrationBuilder.CreateIndex(
                name: "ix_tombstones_deleted_at",
                schema: "sync",
                table: "tombstones",
                column: "deleted_at");

            migrationBuilder.CreateIndex(
                name: "ix_tombstones_scope_id_version",
                schema: "sync",
                table: "tombstones",
                columns: new[] { "scope_id", "version" });

            migrationBuilder.CreateIndex(
                name: "ix_usages_answered_at",
                schema: "ai",
                table: "usages",
                column: "answered_at");

            migrationBuilder.CreateIndex(
                name: "ix_users_auth_user_id",
                schema: "identity",
                table: "users",
                column: "auth_user_id",
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "booking_lots",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "category_orders",
                schema: "shopping");

            migrationBuilder.DropTable(
                name: "cleanup_lease",
                schema: "sync");

            migrationBuilder.DropTable(
                name: "corrections",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "database_identity",
                schema: "sync");

            migrationBuilder.DropTable(
                name: "deleted_users",
                schema: "identity");

            migrationBuilder.DropTable(
                name: "departures",
                schema: "sync");

            migrationBuilder.DropTable(
                name: "invitations",
                schema: "sync");

            migrationBuilder.DropTable(
                name: "item_refinements",
                schema: "ai");

            migrationBuilder.DropTable(
                name: "items",
                schema: "shopping");

            migrationBuilder.DropTable(
                name: "lists",
                schema: "shopping");

            migrationBuilder.DropTable(
                name: "model_price_changes",
                schema: "ai");

            migrationBuilder.DropTable(
                name: "model_prices",
                schema: "ai");

            migrationBuilder.DropTable(
                name: "processed_commands",
                schema: "sync");

            migrationBuilder.DropTable(
                name: "product_import_runs",
                schema: "products");

            migrationBuilder.DropTable(
                name: "products",
                schema: "products");

            migrationBuilder.DropTable(
                name: "profiles",
                schema: "accounts");

            migrationBuilder.DropTable(
                name: "revenuecat_deletions",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "revenuecat_events",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "revenuecat_reconciliation",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "scope_offers",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "setting_changes",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "settings",
                schema: "accounts");

            migrationBuilder.DropTable(
                name: "settings",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "shared_subscription_invitations",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "shared_subscription_joins",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "statuses",
                schema: "accounts");

            migrationBuilder.DropTable(
                name: "subscriptions",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "tombstones",
                schema: "sync");

            migrationBuilder.DropTable(
                name: "usages",
                schema: "ai");

            migrationBuilder.DropTable(
                name: "lots",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "bookings",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "member_entries",
                schema: "sync");

            migrationBuilder.DropTable(
                name: "shared_subscription_members",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "balances",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "scopes",
                schema: "sync");

            migrationBuilder.DropTable(
                name: "shared_subscriptions",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "users",
                schema: "identity");
        }
    }
}
