using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddBalanceDepletionAndAccessChange : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<Guid>(
                name: "access_change_id",
                schema: "billing",
                table: "balances",
                type: "uuid",
                nullable: true);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "depleted_at",
                schema: "billing",
                table: "balances",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.CreateIndex(
                name: "ix_balances_access_change_id",
                schema: "billing",
                table: "balances",
                column: "access_change_id",
                filter: "access_change_id IS NOT NULL");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "ix_balances_access_change_id",
                schema: "billing",
                table: "balances");

            migrationBuilder.DropColumn(
                name: "access_change_id",
                schema: "billing",
                table: "balances");

            migrationBuilder.DropColumn(
                name: "depleted_at",
                schema: "billing",
                table: "balances");
        }
    }
}
