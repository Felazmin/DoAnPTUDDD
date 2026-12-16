using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace SportMatchAPI.Data.Migrations
{
    /// <inheritdoc />
    public partial class StaffShiftWork : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<Guid>(
                name: "CheckInRequestId",
                table: "StaffShifts",
                type: "uniqueidentifier",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "CheckOutRequestId",
                table: "StaffShifts",
                type: "uniqueidentifier",
                nullable: true);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "CheckedInAt",
                table: "StaffShifts",
                type: "datetimeoffset",
                nullable: true);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "CheckedOutAt",
                table: "StaffShifts",
                type: "datetimeoffset",
                nullable: true);

            migrationBuilder.CreateTable(
                name: "ShiftChanges",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    ShiftId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    UserId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OriginalStart = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    OriginalHours = table.Column<int>(type: "int", nullable: false),
                    ShiftRevision = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    ProposedStart = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    ProposedHours = table.Column<int>(type: "int", nullable: false),
                    Reason = table.Column<string>(type: "nvarchar(300)", maxLength: 300, nullable: false),
                    State = table.Column<string>(type: "nvarchar(16)", maxLength: 16, nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    ReviewedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true),
                    ReviewedBy = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    DecisionId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    ReviewNote = table.Column<string>(type: "nvarchar(300)", maxLength: 300, nullable: false),
                    Revision = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_ShiftChanges", x => x.Id);
                    table.CheckConstraint("CK_ShiftChange_Values", "[State] IN ('pending','approved','rejected','withdrawn') AND [OriginalHours] BETWEEN 1 AND 12 AND [ProposedHours] BETWEEN 1 AND 12");
                    table.ForeignKey(
                        name: "FK_ShiftChanges_StaffProfiles_UserId",
                        column: x => x.UserId,
                        principalTable: "StaffProfiles",
                        principalColumn: "UserId",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_ShiftChanges_StaffShifts_ShiftId",
                        column: x => x.ShiftId,
                        principalTable: "StaffShifts",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_ShiftChanges_Users_ReviewedBy",
                        column: x => x.ReviewedBy,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.AddCheckConstraint(
                name: "CK_Shift_Clock",
                table: "StaffShifts",
                sql: "([CheckedInAt] IS NULL AND [CheckInRequestId] IS NULL AND [CheckedOutAt] IS NULL AND [CheckOutRequestId] IS NULL) OR ([CheckedInAt] IS NOT NULL AND [CheckInRequestId] IS NOT NULL AND [Cancelled]=0 AND (([CheckedOutAt] IS NULL AND [CheckOutRequestId] IS NULL) OR ([CheckedOutAt]>=[CheckedInAt] AND [CheckOutRequestId] IS NOT NULL)))");

            migrationBuilder.CreateIndex(
                name: "IX_ShiftChanges_ReviewedBy",
                table: "ShiftChanges",
                column: "ReviewedBy");

            migrationBuilder.CreateIndex(
                name: "IX_ShiftChanges_ShiftId",
                table: "ShiftChanges",
                column: "ShiftId",
                unique: true,
                filter: "[State]='pending'");

            migrationBuilder.CreateIndex(
                name: "IX_ShiftChanges_UserId_CreatedAt",
                table: "ShiftChanges",
                columns: new[] { "UserId", "CreatedAt" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "ShiftChanges");

            migrationBuilder.DropCheckConstraint(
                name: "CK_Shift_Clock",
                table: "StaffShifts");

            migrationBuilder.DropColumn(
                name: "CheckInRequestId",
                table: "StaffShifts");

            migrationBuilder.DropColumn(
                name: "CheckOutRequestId",
                table: "StaffShifts");

            migrationBuilder.DropColumn(
                name: "CheckedInAt",
                table: "StaffShifts");

            migrationBuilder.DropColumn(
                name: "CheckedOutAt",
                table: "StaffShifts");
        }
    }
}
