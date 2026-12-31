using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddAiPause : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<bool>(
                name: "is_ai_paused",
                schema: "accounts",
                table: "statuses",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.CreateTable(
                name: "pause",
                schema: "ai",
                columns: table => new
                {
                    singleton = table.Column<bool>(type: "boolean", nullable: false),
                    is_paused = table.Column<bool>(type: "boolean", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_pause", x => x.singleton);
                    table.CheckConstraint("ck_pause_singleton", "singleton");
                });

            migrationBuilder.CreateTable(
                name: "pause_changes",
                schema: "ai",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    account_id = table.Column<Guid>(type: "uuid", nullable: true),
                    is_paused = table.Column<bool>(type: "boolean", nullable: false),
                    reason = table.Column<string>(type: "text", nullable: false),
                    changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_pause_changes", x => x.id);
                    table.ForeignKey(
                        name: "fk_pause_changes_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.SetNull);
                });

            migrationBuilder.InsertData(
                schema: "ai",
                table: "pause",
                columns: new[] { "singleton", "is_paused" },
                values: new object[] { true, false });

            migrationBuilder.CreateIndex(
                name: "ix_pause_changes_account_id",
                schema: "ai",
                table: "pause_changes",
                column: "account_id");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "pause",
                schema: "ai");

            migrationBuilder.DropTable(
                name: "pause_changes",
                schema: "ai");

            migrationBuilder.DropColumn(
                name: "is_ai_paused",
                schema: "accounts",
                table: "statuses");
        }
    }
}
