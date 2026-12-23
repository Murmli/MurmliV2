using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddSharedSubscriptions : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "shared_subscriptions",
                schema: "billing",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    payer_account_id = table.Column<Guid>(type: "uuid", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_shared_subscriptions", x => x.id);
                    table.ForeignKey(
                        name: "fk_shared_subscriptions_users_payer_account_id",
                        column: x => x.payer_account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "shared_subscription_invitations",
                schema: "billing",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    shared_subscription_id = table.Column<Guid>(type: "uuid", nullable: false),
                    secret_hash = table.Column<byte[]>(type: "bytea", nullable: false),
                    expires_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    is_revoked = table.Column<bool>(type: "boolean", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_shared_subscription_invitations", x => x.id);
                    table.ForeignKey(
                        name: "fk_shared_subscription_invitations_shared_subscriptions",
                        column: x => x.shared_subscription_id,
                        principalSchema: "billing",
                        principalTable: "shared_subscriptions",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "shared_subscription_joins",
                schema: "billing",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    shared_subscription_id = table.Column<Guid>(type: "uuid", nullable: true),
                    account_id = table.Column<Guid>(type: "uuid", nullable: false),
                    state = table.Column<string>(type: "text", nullable: false),
                    ends_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_shared_subscription_joins", x => x.id);
                    table.ForeignKey(
                        name: "fk_shared_subscription_joins_shared_subscriptions",
                        column: x => x.shared_subscription_id,
                        principalSchema: "billing",
                        principalTable: "shared_subscriptions",
                        principalColumn: "id",
                        onDelete: ReferentialAction.SetNull);
                    table.ForeignKey(
                        name: "fk_shared_subscription_joins_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateTable(
                name: "shared_subscription_members",
                schema: "billing",
                columns: table => new
                {
                    id = table.Column<Guid>(type: "uuid", nullable: false),
                    shared_subscription_id = table.Column<Guid>(type: "uuid", nullable: false),
                    account_id = table.Column<Guid>(type: "uuid", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_shared_subscription_members", x => x.id);
                    table.ForeignKey(
                        name: "fk_shared_subscription_members_shared_subscriptions",
                        column: x => x.shared_subscription_id,
                        principalSchema: "billing",
                        principalTable: "shared_subscriptions",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_shared_subscription_members_users_account_id",
                        column: x => x.account_id,
                        principalSchema: "identity",
                        principalTable: "users",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "ix_shared_subscription_invitations_shared_subscription_id",
                schema: "billing",
                table: "shared_subscription_invitations",
                column: "shared_subscription_id");

            migrationBuilder.CreateIndex(
                name: "ux_shared_subscription_invitations_secret_hash",
                schema: "billing",
                table: "shared_subscription_invitations",
                column: "secret_hash",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_shared_subscription_joins_account_id",
                schema: "billing",
                table: "shared_subscription_joins",
                column: "account_id");

            migrationBuilder.CreateIndex(
                name: "ux_shared_subscription_joins_shared_subscription_id_account_id",
                schema: "billing",
                table: "shared_subscription_joins",
                columns: new[] { "shared_subscription_id", "account_id" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ix_shared_subscription_members_shared_subscription_id",
                schema: "billing",
                table: "shared_subscription_members",
                column: "shared_subscription_id");

            migrationBuilder.CreateIndex(
                name: "ux_shared_subscription_members_account_id",
                schema: "billing",
                table: "shared_subscription_members",
                column: "account_id",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "ux_shared_subscriptions_payer_account_id",
                schema: "billing",
                table: "shared_subscriptions",
                column: "payer_account_id",
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "shared_subscription_invitations",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "shared_subscription_joins",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "shared_subscription_members",
                schema: "billing");

            migrationBuilder.DropTable(
                name: "shared_subscriptions",
                schema: "billing");
        }
    }
}
