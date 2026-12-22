using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddSubscriptions : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "subscription_id",
                schema: "billing",
                table: "lots",
                type: "text",
                nullable: true);

            migrationBuilder.AddColumn<bool>(
                name: "is_refund_locked",
                schema: "billing",
                table: "balances",
                type: "boolean",
                nullable: false,
                defaultValue: false);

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

            migrationBuilder.InsertData(
                schema: "billing",
                table: "revenuecat_reconciliation",
                columns: new[] { "singleton", "next_run_at" },
                values: new object[] { true, new DateTimeOffset(new DateTime(1970, 1, 1, 0, 0, 0, 0, DateTimeKind.Unspecified), new TimeSpan(0, 0, 0, 0, 0)) });

            migrationBuilder.CreateIndex(
                name: "ux_revenuecat_events_event_id",
                schema: "billing",
                table: "revenuecat_events",
                column: "event_id",
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "revenuecat_events",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "revenuecat_reconciliation",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "subscriptions",
                schema: "billing");

            migrationBuilder.DropColumn(
                name: "subscription_id",
                schema: "billing",
                table: "lots");

            migrationBuilder.DropColumn(
                name: "is_refund_locked",
                schema: "billing",
                table: "balances");
        }
    }
}
