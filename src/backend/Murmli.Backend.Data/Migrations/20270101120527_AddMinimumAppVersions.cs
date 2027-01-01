using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

#pragma warning disable CA1814 // Prefer jagged arrays over multidimensional

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddMinimumAppVersions : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.EnsureSchema(
                name: "app");

            migrationBuilder.CreateTable(
                name: "minimum_version_changes",
                schema: "app",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    platform = table.Column<string>(type: "text", nullable: false),
                    account_id = table.Column<Guid>(type: "uuid", nullable: true),
                    old_version = table.Column<string>(type: "text", nullable: true),
                    new_version = table.Column<string>(type: "text", nullable: true),
                    reason = table.Column<string>(type: "text", nullable: false),
                    changed_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_minimum_version_changes", x => x.id);
                    table.ForeignKey(
                        name: "fk_minimum_version_changes_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.SetNull);
                });

            migrationBuilder.CreateTable(
                name: "minimum_versions",
                schema: "app",
                columns: table => new
                {
                    platform = table.Column<string>(type: "text", nullable: false),
                    version = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_minimum_versions", x => x.platform);
                });

            migrationBuilder.InsertData(
                schema: "app",
                table: "minimum_versions",
                columns: new[] { "platform", "version" },
                values: new object[,]
                {
                    { "android", null },
                    { "ios", null }
                });

            migrationBuilder.CreateIndex(
                name: "ix_minimum_version_changes_account_id",
                schema: "app",
                table: "minimum_version_changes",
                column: "account_id");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "minimum_version_changes",
                schema: "app");

            migrationBuilder.DropTable(
                name: "minimum_versions",
                schema: "app");
        }
    }
}
