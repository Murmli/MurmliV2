using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddOwnershipOffers : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "ownership_offered_at",
                schema: "sync",
                table: "member_entries",
                type: "timestamp with time zone",
                nullable: true);

            migrationBuilder.CreateIndex(
                name: "ux_member_entries_scope_id_owner",
                schema: "sync",
                table: "member_entries",
                column: "scope_id",
                unique: true,
                filter: "role = 'owner'");

            migrationBuilder.CreateIndex(
                name: "ux_member_entries_scope_id_ownership_offer",
                schema: "sync",
                table: "member_entries",
                column: "scope_id",
                unique: true,
                filter: "ownership_offered_at IS NOT NULL");

            migrationBuilder.AddCheckConstraint(
                name: "ck_member_entries_ownership_offer",
                schema: "sync",
                table: "member_entries",
                sql: "ownership_offered_at IS NULL OR (state = 'active' AND role = 'member')");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "ux_member_entries_scope_id_owner",
                schema: "sync",
                table: "member_entries");

            migrationBuilder.DropIndex(
                name: "ux_member_entries_scope_id_ownership_offer",
                schema: "sync",
                table: "member_entries");

            migrationBuilder.DropCheckConstraint(
                name: "ck_member_entries_ownership_offer",
                schema: "sync",
                table: "member_entries");

            migrationBuilder.DropColumn(
                name: "ownership_offered_at",
                schema: "sync",
                table: "member_entries");
        }
    }
}
