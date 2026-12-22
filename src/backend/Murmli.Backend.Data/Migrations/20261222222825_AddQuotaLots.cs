using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddQuotaLots : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "period_starts_at",
                schema: "billing",
                table: "lots",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.CreateIndex(
                name: "ux_lots_subscription_id_period_starts_at",
                schema: "billing",
                table: "lots",
                columns: new[] { "subscription_id", "period_starts_at" },
                unique: true);

            migrationBuilder.AddCheckConstraint(
                name: "ck_lots_period",
                schema: "billing",
                table: "lots",
                sql: "(subscription_id IS NULL) = (period_starts_at IS NULL)");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "ux_lots_subscription_id_period_starts_at",
                schema: "billing",
                table: "lots");

            migrationBuilder.DropCheckConstraint(
                name: "ck_lots_period",
                schema: "billing",
                table: "lots");

            migrationBuilder.DropColumn(
                name: "period_starts_at",
                schema: "billing",
                table: "lots");
        }
    }
}
