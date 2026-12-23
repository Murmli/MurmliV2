using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddAccountStatuses : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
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

            migrationBuilder.CreateIndex(
                name: "ix_statuses_scope_id_version",
                schema: "accounts",
                table: "statuses",
                columns: new[] { "scope_id", "version" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "statuses",
                schema: "accounts");
        }
    }
}
