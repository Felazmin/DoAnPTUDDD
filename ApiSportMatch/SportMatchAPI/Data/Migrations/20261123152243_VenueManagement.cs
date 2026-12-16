using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace SportMatchAPI.Data.Migrations
{
    /// <inheritdoc />
    public partial class VenueManagement : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropCheckConstraint(
                name: "CK_Booking_Total",
                table: "Bookings");

            migrationBuilder.AddColumn<bool>(
                name: "Active",
                table: "Venues",
                type: "bit",
                nullable: false,
                defaultValue: false);

            migrationBuilder.AddColumn<string>(
                name: "Address",
                table: "Venues",
                type: "nvarchar(400)",
                maxLength: 400,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<string>(
                name: "Phone",
                table: "Venues",
                type: "nvarchar(10)",
                maxLength: 10,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<byte[]>(
                name: "Revision",
                table: "Venues",
                type: "rowversion",
                rowVersion: true,
                nullable: false,
                defaultValue: new byte[0]);

            migrationBuilder.AddColumn<string>(
                name: "Sport",
                table: "Venues",
                type: "nvarchar(40)",
                maxLength: 40,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<byte[]>(
                name: "Revision",
                table: "Courts",
                type: "rowversion",
                rowVersion: true,
                nullable: false,
                defaultValue: new byte[0]);

            migrationBuilder.AddColumn<string>(
                name: "HourlyRatesJson",
                table: "Bookings",
                type: "nvarchar(100)",
                maxLength: 100,
                nullable: false,
                defaultValue: "");

            migrationBuilder.CreateTable(
                name: "CourtBlocks",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CourtId = table.Column<int>(type: "int", nullable: false),
                    Date = table.Column<DateOnly>(type: "date", nullable: false),
                    StartHour = table.Column<int>(type: "int", nullable: false),
                    Hours = table.Column<int>(type: "int", nullable: false),
                    Reason = table.Column<string>(type: "nvarchar(300)", maxLength: 300, nullable: false),
                    Revision = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_CourtBlocks", x => x.Id);
                    table.CheckConstraint("CK_Block_Time", "[StartHour] >= 0 AND [Hours] BETWEEN 1 AND 24 AND [StartHour] + [Hours] <= 24");
                    table.ForeignKey(
                        name: "FK_CourtBlocks_Courts_CourtId",
                        column: x => x.CourtId,
                        principalTable: "Courts",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "PriceBands",
                columns: table => new
                {
                    Id = table.Column<int>(type: "int", nullable: false)
                        .Annotation("SqlServer:Identity", "1, 1"),
                    CourtId = table.Column<int>(type: "int", nullable: false),
                    Weekday = table.Column<int>(type: "int", nullable: false),
                    FromHour = table.Column<int>(type: "int", nullable: false),
                    ToHour = table.Column<int>(type: "int", nullable: false),
                    FromDate = table.Column<DateOnly>(type: "date", nullable: false),
                    ToDate = table.Column<DateOnly>(type: "date", nullable: false),
                    Price = table.Column<int>(type: "int", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_PriceBands", x => x.Id);
                    table.CheckConstraint("CK_Band_Values", "[Weekday] BETWEEN 1 AND 7 AND [FromHour] >= 0 AND [ToHour] <= 24 AND [FromHour] < [ToHour] AND [FromDate] <= [ToDate] AND [Price] BETWEEN 10000 AND 1000000 AND [Price] % 1000 = 0");
                    table.ForeignKey(
                        name: "FK_PriceBands_Courts_CourtId",
                        column: x => x.CourtId,
                        principalTable: "Courts",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.AddCheckConstraint(
                name: "CK_Booking_Total",
                table: "Bookings",
                sql: "[HourlyPrice] > 0 AND [Total] > 0");

            migrationBuilder.CreateIndex(
                name: "IX_CourtBlocks_CourtId_Date",
                table: "CourtBlocks",
                columns: new[] { "CourtId", "Date" });

            migrationBuilder.CreateIndex(
                name: "IX_PriceBands_CourtId_Weekday",
                table: "PriceBands",
                columns: new[] { "CourtId", "Weekday" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "CourtBlocks");

            migrationBuilder.DropTable(
                name: "PriceBands");

            migrationBuilder.DropCheckConstraint(
                name: "CK_Booking_Total",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "Active",
                table: "Venues");

            migrationBuilder.DropColumn(
                name: "Address",
                table: "Venues");

            migrationBuilder.DropColumn(
                name: "Phone",
                table: "Venues");

            migrationBuilder.DropColumn(
                name: "Revision",
                table: "Venues");

            migrationBuilder.DropColumn(
                name: "Sport",
                table: "Venues");

            migrationBuilder.DropColumn(
                name: "Revision",
                table: "Courts");

            migrationBuilder.DropColumn(
                name: "HourlyRatesJson",
                table: "Bookings");

            migrationBuilder.AddCheckConstraint(
                name: "CK_Booking_Total",
                table: "Bookings",
                sql: "[HourlyPrice] > 0 AND [Total] = [HourlyPrice] * [Hours]");
        }
    }
}
