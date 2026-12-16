using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace SportMatchAPI.Data.Migrations
{
    /// <inheritdoc />
    public partial class CommunityMembershipApproval : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<Guid>(
                name: "Id",
                table: "CommunityMember",
                type: "uniqueidentifier",
                nullable: false,
                defaultValueSql: "NEWID()");

            migrationBuilder.AddColumn<byte[]>(
                name: "Revision",
                table: "CommunityMember",
                type: "rowversion",
                rowVersion: true,
                nullable: false,
                defaultValue: new byte[0]);

            migrationBuilder.AddColumn<string>(
                name: "State",
                table: "CommunityMember",
                type: "nvarchar(16)",
                maxLength: 16,
                nullable: false,
                defaultValue: "approved");

            migrationBuilder.AddColumn<bool>(
                name: "RequiresApproval",
                table: "CommunityGroup",
                type: "bit",
                nullable: false,
                defaultValue: false);

            migrationBuilder.CreateIndex(
                name: "IX_CommunityMember_Id",
                table: "CommunityMember",
                column: "Id",
                unique: true);

            migrationBuilder.AddCheckConstraint(
                name: "CK_CommunityMember_State",
                table: "CommunityMember",
                sql: "[State] IN ('pending','approved')");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_CommunityMember_Id",
                table: "CommunityMember");

            migrationBuilder.DropCheckConstraint(
                name: "CK_CommunityMember_State",
                table: "CommunityMember");

            migrationBuilder.DropColumn(
                name: "Id",
                table: "CommunityMember");

            migrationBuilder.DropColumn(
                name: "Revision",
                table: "CommunityMember");

            migrationBuilder.DropColumn(
                name: "State",
                table: "CommunityMember");

            migrationBuilder.DropColumn(
                name: "RequiresApproval",
                table: "CommunityGroup");
        }
    }
}
