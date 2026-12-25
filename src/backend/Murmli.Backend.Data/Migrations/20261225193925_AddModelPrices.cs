using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddModelPrices : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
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
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "model_price_changes",
                schema: "ai");

            migrationBuilder.DropTable(
                name: "model_prices",
                schema: "ai");
        }
    }
}
