using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddAccountLocks : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<bool>(
                name: "is_locked",
                schema: "identity",
                table: "users",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.AddColumn<bool>(
                name: "is_locked",
                schema: "accounts",
                table: "statuses",
                type: "boolean",
                nullable: false,
                defaultValue: false);

            migrationBuilder.CreateTable(
                name: "account_lock_changes",
                schema: "identity",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    account_id = table.Column<Guid>(type: "uuid", nullable: false),
                    is_locked = table.Column<bool>(type: "boolean", nullable: false),
                    reason = table.Column<string>(type: "text", nullable: false),
                    changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    author_account_id = table.Column<Guid>(type: "uuid", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_account_lock_changes", x => x.id);
                    table.ForeignKey(
                        name: "fk_account_lock_changes_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_account_lock_changes_users_author_account_id",
                        column: x => x.author_account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.SetNull);
                });

            migrationBuilder.AddCheckConstraint(
                name: "ck_users_lock",
                schema: "identity",
                table: "users",
                sql: "NOT is_locked OR (ai_excluded_until IS NOT NULL AND NOT 'admin' = ANY (roles))");

            migrationBuilder.CreateIndex(
                name: "ix_account_lock_changes_account_id",
                schema: "identity",
                table: "account_lock_changes",
                column: "account_id");

            migrationBuilder.CreateIndex(
                name: "ix_account_lock_changes_author_account_id",
                schema: "identity",
                table: "account_lock_changes",
                column: "author_account_id");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "account_lock_changes",
                schema: "identity");

            migrationBuilder.DropCheckConstraint(
                name: "ck_users_lock",
                schema: "identity",
                table: "users");

            migrationBuilder.DropColumn(
                name: "is_locked",
                schema: "identity",
                table: "users");

            migrationBuilder.DropColumn(
                name: "is_locked",
                schema: "accounts",
                table: "statuses");
        }
    }
}
