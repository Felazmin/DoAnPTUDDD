using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace SportMatchAPI.Data.Migrations
{
    /// <inheritdoc />
    public partial class BookingVouchers : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "BookingVoucherCampaign",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    IssuerId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OwnerId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    Code = table.Column<string>(type: "nvarchar(30)", maxLength: 30, nullable: false),
                    Title = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    VenueId = table.Column<string>(type: "nvarchar(80)", maxLength: 80, nullable: true),
                    Sport = table.Column<string>(type: "nvarchar(40)", maxLength: 40, nullable: false),
                    Kind = table.Column<string>(type: "nvarchar(10)", maxLength: 10, nullable: false),
                    Value = table.Column<int>(type: "int", nullable: false),
                    MaxDiscount = table.Column<int>(type: "int", nullable: false),
                    Minimum = table.Column<int>(type: "int", nullable: false),
                    FromDate = table.Column<DateOnly>(type: "date", nullable: false),
                    ToDate = table.Column<DateOnly>(type: "date", nullable: false),
                    TotalLimit = table.Column<int>(type: "int", nullable: false),
                    PerCustomerLimit = table.Column<int>(type: "int", nullable: false),
                    Active = table.Column<bool>(type: "bit", nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    UpdatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    UpdatedBy = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CreateHash = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    LastRequestId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    LastRequestHash = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    Revision = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_BookingVoucherCampaign", x => x.Id);
                    table.CheckConstraint("CK_Voucher_Rules", "[TotalLimit]>0 AND [PerCustomerLimit]>0 AND [PerCustomerLimit]<=[TotalLimit] AND [Minimum]>=0 AND [ToDate]>=[FromDate] AND (([Kind]='percent' AND [Value] BETWEEN 1 AND 90 AND [MaxDiscount]>0) OR ([Kind]='amount' AND [Value]>0 AND [Minimum]>=[Value]+1000))");
                    table.ForeignKey(
                        name: "FK_BookingVoucherCampaign_Users_IssuerId",
                        column: x => x.IssuerId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_BookingVoucherCampaign_Users_OwnerId",
                        column: x => x.OwnerId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_BookingVoucherCampaign_Venues_VenueId",
                        column: x => x.VenueId,
                        principalTable: "Venues",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "BookingVoucherUse",
                columns: table => new
                {
                    BookingId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CampaignId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CustomerId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Code = table.Column<string>(type: "nvarchar(30)", maxLength: 30, nullable: false),
                    Title = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    CampaignRevision = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    Subtotal = table.Column<int>(type: "int", nullable: false),
                    Discount = table.Column<int>(type: "int", nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    ReleasedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_BookingVoucherUse", x => x.BookingId);
                    table.CheckConstraint("CK_VoucherUse_Money", "[Discount]>0 AND [Subtotal]>[Discount]");
                    table.ForeignKey(
                        name: "FK_BookingVoucherUse_BookingVoucherCampaign_CampaignId",
                        column: x => x.CampaignId,
                        principalTable: "BookingVoucherCampaign",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_BookingVoucherUse_Bookings_BookingId",
                        column: x => x.BookingId,
                        principalTable: "Bookings",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_BookingVoucherUse_Users_CustomerId",
                        column: x => x.CustomerId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateIndex(
                name: "IX_BookingVoucherCampaign_Code",
                table: "BookingVoucherCampaign",
                column: "Code",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_BookingVoucherCampaign_IssuerId",
                table: "BookingVoucherCampaign",
                column: "IssuerId");

            migrationBuilder.CreateIndex(
                name: "IX_BookingVoucherCampaign_OwnerId",
                table: "BookingVoucherCampaign",
                column: "OwnerId");

            migrationBuilder.CreateIndex(
                name: "IX_BookingVoucherCampaign_VenueId",
                table: "BookingVoucherCampaign",
                column: "VenueId");

            migrationBuilder.CreateIndex(
                name: "IX_BookingVoucherUse_CampaignId_CustomerId_ReleasedAt",
                table: "BookingVoucherUse",
                columns: new[] { "CampaignId", "CustomerId", "ReleasedAt" });

            migrationBuilder.CreateIndex(
                name: "IX_BookingVoucherUse_CustomerId",
                table: "BookingVoucherUse",
                column: "CustomerId");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "BookingVoucherUse");

            migrationBuilder.DropTable(
                name: "BookingVoucherCampaign");
        }
    }
}
