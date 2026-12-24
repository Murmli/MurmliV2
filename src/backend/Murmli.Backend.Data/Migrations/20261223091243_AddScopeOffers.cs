using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Murmli.Backend.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddScopeOffers : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "scope_offers",
                schema: "billing",
                columns: table => new
                {
                    scope_id = table.Column<Guid>(type: "uuid", nullable: false),
                    recipient_member_id = table.Column<Guid>(type: "uuid", nullable: false),
                    sender_member_id = table.Column<Guid>(type: "uuid", nullable: false),
                    expires_at = table.Column<DateTimeOffset>(type: "timestamp with time zone", nullable: false),
                    answer = table.Column<string>(type: "text", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("pk_scope_offers", x => new { x.scope_id, x.recipient_member_id });
                    table.ForeignKey(
                        name: "fk_scope_offers_scopes_scope_id",
                        column: x => x.scope_id,
                        principalSchema: "sync",
                        principalTable: "scopes",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_scope_offers_shared_subscription_members_recipient",
                        column: x => x.recipient_member_id,
                        principalSchema: "billing",
                        principalTable: "shared_subscription_members",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                    table.ForeignKey(
                        name: "fk_scope_offers_shared_subscription_members_sender",
                        column: x => x.sender_member_id,
                        principalSchema: "billing",
                        principalTable: "shared_subscription_members",
                        principalColumn: "id",
                        onDelete: ReferentialAction.Cascade);
                });

            migrationBuilder.CreateIndex(
                name: "ix_scope_offers_recipient_member_id",
                schema: "billing",
                table: "scope_offers",
                column: "recipient_member_id");

            migrationBuilder.CreateIndex(
                name: "ix_scope_offers_sender_member_id",
                schema: "billing",
                table: "scope_offers",
                column: "sender_member_id");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "scope_offers",
                schema: "billing");
        }
    }
}
