using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace SportMatchAPI.Data.Migrations
{
    /// <inheritdoc />
    public partial class FirebaseAccountLinkStep5 : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "VerifiedEmail",
                table: "FirebaseIdentity",
                type: "nvarchar(160)",
                maxLength: 160,
                nullable: true);

            migrationBuilder.CreateTable(
                name: "FirebaseLinkAction",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    UserId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Hash = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_FirebaseLinkAction", x => x.Id);
                    table.ForeignKey(
                        name: "FK_FirebaseLinkAction_Users_UserId",
                        column: x => x.UserId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateIndex(
                name: "IX_FirebaseIdentity_ProjectId_VerifiedEmail",
                table: "FirebaseIdentity",
                columns: new[] { "ProjectId", "VerifiedEmail" },
                unique: true,
                filter: "[VerifiedEmail] IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "IX_FirebaseLinkAction_UserId_CreatedAt",
                table: "FirebaseLinkAction",
                columns: new[] { "UserId", "CreatedAt" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "FirebaseLinkAction");

            migrationBuilder.DropIndex(
                name: "IX_FirebaseIdentity_ProjectId_VerifiedEmail",
                table: "FirebaseIdentity");

            migrationBuilder.DropColumn(
                name: "VerifiedEmail",
                table: "FirebaseIdentity");
        }
    }
}
