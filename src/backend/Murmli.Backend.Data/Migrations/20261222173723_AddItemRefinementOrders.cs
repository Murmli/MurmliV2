using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddItemRefinementOrders : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.Sql("TRUNCATE ai.item_refinements;");

            migrationBuilder.DropForeignKey(
                name: "fk_item_refinements_items_item_id",
                schema: "ai",
                table: "item_refinements");

            migrationBuilder.DropForeignKey(
                name: "fk_item_refinements_users_account_id",
                schema: "ai",
                table: "item_refinements");

            migrationBuilder.AddColumn<Guid>(
                name: "order_id",
                schema: "ai",
                table: "item_refinements",
                type: "uuid",
                nullable: false);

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

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "fk_item_refinements_balances_account_id",
                schema: "ai",
                table: "item_refinements");

            migrationBuilder.DropColumn(
                name: "order_id",
                schema: "ai",
                table: "item_refinements");

            migrationBuilder.AddForeignKey(
                name: "fk_item_refinements_items_item_id",
                schema: "ai",
                table: "item_refinements",
                column: "item_id",
                principalSchema: "shopping",
                principalTable: "items",
                principalColumn: "id",
                onDelete: ReferentialAction.Cascade);

            migrationBuilder.AddForeignKey(
                name: "fk_item_refinements_users_account_id",
                schema: "ai",
                table: "item_refinements",
                column: "account_id",
                principalSchema: "identity",
                principalTable: "users",
                principalColumn: "id",
                onDelete: ReferentialAction.Cascade);
        }
    }
}
