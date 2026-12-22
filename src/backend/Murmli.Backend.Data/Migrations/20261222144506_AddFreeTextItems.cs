using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddFreeTextItems : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<bool>(
                name: "ai_pending",
                schema: "shopping",
                table: "items",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.AddColumn<bool>(
                name: "free_text",
                schema: "shopping",
                table: "items",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "free_text_arrived_at",
                schema: "shopping",
                table: "items",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.CreateIndex(
                name: "ix_items_free_text_arrived_at",
                schema: "shopping",
                table: "items",
                column: "free_text_arrived_at",
                filter: "ai_pending AND NOT checked");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "ix_items_free_text_arrived_at",
                schema: "shopping",
                table: "items");

            migrationBuilder.DropColumn(
                name: "ai_pending",
                schema: "shopping",
                table: "items");

            migrationBuilder.DropColumn(
                name: "free_text",
                schema: "shopping",
                table: "items");

            migrationBuilder.DropColumn(
                name: "free_text_arrived_at",
                schema: "shopping",
                table: "items");
        }
    }
}
