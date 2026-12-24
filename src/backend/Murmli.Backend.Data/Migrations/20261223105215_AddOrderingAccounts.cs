using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddOrderingAccounts : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "fk_item_refinements_balances_account_id",
                schema: "ai",
                table: "item_refinements");

            migrationBuilder.AddColumn<Guid>(
                name: "ordering_account_id",
                schema: "billing",
                table: "bookings",
                type: "uuid",
                nullable: true);

            // Without an account they would count as orders of a deleted one
            migrationBuilder.Sql("UPDATE billing.bookings SET ordering_account_id = account_id WHERE action_kind IS NOT NULL;");

            migrationBuilder.CreateIndex(
                name: "ix_bookings_ordering_account_id",
                schema: "billing",
                table: "bookings",
                column: "ordering_account_id");

            migrationBuilder.AddForeignKey(
                name: "fk_bookings_balances_ordering_account_id",
                schema: "billing",
                table: "bookings",
                column: "ordering_account_id",
                principalSchema: "billing",
                principalTable: "balances",
                principalColumn: "account_id",
                onDelete: ReferentialAction.SetNull);

            migrationBuilder.AddForeignKey(
                name: "fk_item_refinements_balances_account_id",
                schema: "ai",
                table: "item_refinements",
                column: "account_id",
                principalSchema: "billing",
                principalTable: "balances",
                principalColumn: "account_id",
                onDelete: ReferentialAction.SetNull);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "fk_bookings_balances_ordering_account_id",
                schema: "billing",
                table: "bookings");

            migrationBuilder.DropForeignKey(
                name: "fk_item_refinements_balances_account_id",
                schema: "ai",
                table: "item_refinements");

            migrationBuilder.DropIndex(
                name: "ix_bookings_ordering_account_id",
                schema: "billing",
                table: "bookings");

            migrationBuilder.DropColumn(
                name: "ordering_account_id",
                schema: "billing",
                table: "bookings");

            migrationBuilder.AddForeignKey(
                name: "fk_item_refinements_balances_account_id",
                schema: "ai",
                table: "item_refinements",
                column: "account_id",
                principalSchema: "billing",
                principalTable: "balances",
                principalColumn: "account_id",
                onDelete: ReferentialAction.Cascade);
        }
    }
}
