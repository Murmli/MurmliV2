using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddSyncDepartures : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "departures",
                schema: "sync",
                columns: table => new
                {
                    account_id = table.Column<Guid>(type: "uuid", nullable: false),
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_departures", x => new { x.account_id, x.scope_id });
                    table.ForeignKey(
                        name: "fk_departures_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "ix_member_entries_scope_id_former",
                schema: "sync",
                table: "member_entries",
                column: "scope_id",
                filter: "state = 'former'");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "departures",
                schema: "sync");

            migrationBuilder.DropIndex(
                name: "ix_member_entries_scope_id_former",
                schema: "sync",
                table: "member_entries");
        }
    }
}
