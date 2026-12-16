using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace SportMatchAPI.Data.Migrations
{
    /// <inheritdoc />
    public partial class SocialTickets : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "SocialEvents",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    VenueId = table.Column<string>(type: "nvarchar(80)", maxLength: 80, nullable: false),
                    Title = table.Column<string>(type: "nvarchar(150)", maxLength: 150, nullable: false),
                    Description = table.Column<string>(type: "nvarchar(2000)", maxLength: 2000, nullable: false),
                    Start = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    Minutes = table.Column<int>(type: "int", nullable: false),
                    Capacity = table.Column<int>(type: "int", nullable: false),
                    Price = table.Column<int>(type: "int", nullable: false),
                    Active = table.Column<bool>(type: "bit", nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    CancelledAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true),
                    CancellationRequestId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    CancelReason = table.Column<string>(type: "nvarchar(300)", maxLength: 300, nullable: false),
                    CreateHash = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    Revision = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_SocialEvents", x => x.Id);
                    table.CheckConstraint("CK_SocialEvent_Values", "[Minutes] BETWEEN 30 AND 240 AND [Minutes]%30=0 AND [Capacity] BETWEEN 2 AND 500 AND [Price] BETWEEN 10000 AND 1000000 AND [Price]%1000=0");
                    table.ForeignKey(
                        name: "FK_SocialEvents_Venues_VenueId",
                        column: x => x.VenueId,
                        principalTable: "Venues",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "SocialCourts",
                columns: table => new
                {
                    EventId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CourtId = table.Column<int>(type: "int", nullable: false),
                    BlockId = table.Column<Guid>(type: "uniqueidentifier", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_SocialCourts", x => new { x.EventId, x.CourtId });
                    table.ForeignKey(
                        name: "FK_SocialCourts_CourtBlocks_BlockId",
                        column: x => x.BlockId,
                        principalTable: "CourtBlocks",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_SocialCourts_Courts_CourtId",
                        column: x => x.CourtId,
                        principalTable: "Courts",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_SocialCourts_SocialEvents_EventId",
                        column: x => x.EventId,
                        principalTable: "SocialEvents",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "SocialActions",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OrderId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    ActorId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    Kind = table.Column<string>(type: "nvarchar(20)", maxLength: 20, nullable: false),
                    Hash = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    Note = table.Column<string>(type: "nvarchar(300)", maxLength: 300, nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_SocialActions", x => x.Id);
                    table.ForeignKey(
                        name: "FK_SocialActions_Users_ActorId",
                        column: x => x.ActorId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "SocialOrders",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    EventId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CustomerId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Quantity = table.Column<int>(type: "int", nullable: false),
                    UnitPrice = table.Column<int>(type: "int", nullable: false),
                    Total = table.Column<int>(type: "int", nullable: false),
                    EventTitle = table.Column<string>(type: "nvarchar(150)", maxLength: 150, nullable: false),
                    VenueName = table.Column<string>(type: "nvarchar(200)", maxLength: 200, nullable: false),
                    VenueAddress = table.Column<string>(type: "nvarchar(400)", maxLength: 400, nullable: false),
                    Start = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    Minutes = table.Column<int>(type: "int", nullable: false),
                    ContactName = table.Column<string>(type: "nvarchar(60)", maxLength: 60, nullable: false),
                    ContactPhone = table.Column<string>(type: "nvarchar(10)", maxLength: 10, nullable: false),
                    Note = table.Column<string>(type: "nvarchar(300)", maxLength: 300, nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    Deadline = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    PaymentState = table.Column<string>(type: "nvarchar(20)", maxLength: 20, nullable: false),
                    DraftProofId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    CurrentProofId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    PaidAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true),
                    PaidBy = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    CheckedInAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true),
                    CheckedInBy = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    CancellationState = table.Column<string>(type: "nvarchar(16)", maxLength: 16, nullable: false),
                    CancelledAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true),
                    CancelReason = table.Column<string>(type: "nvarchar(300)", maxLength: 300, nullable: false),
                    ReviewNote = table.Column<string>(type: "nvarchar(300)", maxLength: 300, nullable: false),
                    RefundAmount = table.Column<int>(type: "int", nullable: false),
                    RefundedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true),
                    RefundedBy = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    RefundMethod = table.Column<string>(type: "nvarchar(16)", maxLength: 16, nullable: false),
                    RefundReference = table.Column<string>(type: "nvarchar(100)", maxLength: 100, nullable: false),
                    QrSecret = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    CreateHash = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    Revision = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_SocialOrders", x => x.Id);
                    table.CheckConstraint("CK_SocialOrder_State", "[PaymentState] IN ('awaiting_proof','pending','rejected','paid') AND [CancellationState] IN ('none','requested','rejected','approved','expired') AND (([CancelledAt] IS NULL AND [CancellationState] NOT IN ('approved','expired')) OR ([CancelledAt] IS NOT NULL AND [CancellationState] IN ('approved','expired'))) AND (([PaidAt] IS NULL AND [PaidBy] IS NULL AND [PaymentState]<>'paid') OR ([PaidAt] IS NOT NULL AND [PaidBy] IS NOT NULL AND [PaymentState]='paid')) AND ([CheckedInAt] IS NULL OR ([PaidAt] IS NOT NULL AND [CancelledAt] IS NULL)) AND ([RefundedAt] IS NULL OR ([PaidAt] IS NOT NULL AND [CancelledAt] IS NOT NULL AND [RefundedBy] IS NOT NULL AND [RefundAmount]>0 AND [RefundMethod] IN ('cash','transfer')))");
                    table.CheckConstraint("CK_SocialOrder_Values", "[Quantity] BETWEEN 1 AND 2 AND [UnitPrice] BETWEEN 10000 AND 1000000 AND [Total]=CASE WHEN [Quantity]=2 THEN [UnitPrice]*18/10 ELSE [UnitPrice] END AND [RefundAmount] BETWEEN 0 AND [Total]");
                    table.ForeignKey(
                        name: "FK_SocialOrders_SocialEvents_EventId",
                        column: x => x.EventId,
                        principalTable: "SocialEvents",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_SocialOrders_Users_CheckedInBy",
                        column: x => x.CheckedInBy,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_SocialOrders_Users_CustomerId",
                        column: x => x.CustomerId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_SocialOrders_Users_PaidBy",
                        column: x => x.PaidBy,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_SocialOrders_Users_RefundedBy",
                        column: x => x.RefundedBy,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "SocialProofs",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OrderId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    FileName = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    ContentType = table.Column<string>(type: "nvarchar(40)", maxLength: 40, nullable: false),
                    Size = table.Column<long>(type: "bigint", nullable: false),
                    Hash = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    SubmittedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_SocialProofs", x => x.Id);
                    table.CheckConstraint("CK_SocialProof_Size", "[Size] BETWEEN 1 AND 400000");
                    table.ForeignKey(
                        name: "FK_SocialProofs_SocialOrders_OrderId",
                        column: x => x.OrderId,
                        principalTable: "SocialOrders",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateIndex(
                name: "IX_SocialActions_ActorId",
                table: "SocialActions",
                column: "ActorId");

            migrationBuilder.CreateIndex(
                name: "IX_SocialActions_OrderId",
                table: "SocialActions",
                column: "OrderId");

            migrationBuilder.CreateIndex(
                name: "IX_SocialCourts_BlockId",
                table: "SocialCourts",
                column: "BlockId");

            migrationBuilder.CreateIndex(
                name: "IX_SocialCourts_CourtId",
                table: "SocialCourts",
                column: "CourtId");

            migrationBuilder.CreateIndex(
                name: "IX_SocialEvents_VenueId_Start",
                table: "SocialEvents",
                columns: new[] { "VenueId", "Start" });

            migrationBuilder.CreateIndex(
                name: "IX_SocialOrders_CheckedInBy",
                table: "SocialOrders",
                column: "CheckedInBy");

            migrationBuilder.CreateIndex(
                name: "IX_SocialOrders_CurrentProofId",
                table: "SocialOrders",
                column: "CurrentProofId");

            migrationBuilder.CreateIndex(
                name: "IX_SocialOrders_CustomerId_CreatedAt",
                table: "SocialOrders",
                columns: new[] { "CustomerId", "CreatedAt" });

            migrationBuilder.CreateIndex(
                name: "IX_SocialOrders_DraftProofId",
                table: "SocialOrders",
                column: "DraftProofId");

            migrationBuilder.CreateIndex(
                name: "IX_SocialOrders_EventId_Deadline",
                table: "SocialOrders",
                columns: new[] { "EventId", "Deadline" });

            migrationBuilder.CreateIndex(
                name: "IX_SocialOrders_PaidBy",
                table: "SocialOrders",
                column: "PaidBy");

            migrationBuilder.CreateIndex(
                name: "IX_SocialOrders_RefundedBy",
                table: "SocialOrders",
                column: "RefundedBy");

            migrationBuilder.CreateIndex(
                name: "IX_SocialProofs_OrderId",
                table: "SocialProofs",
                column: "OrderId");

            migrationBuilder.AddForeignKey(
                name: "FK_SocialActions_SocialOrders_OrderId",
                table: "SocialActions",
                column: "OrderId",
                principalTable: "SocialOrders",
                principalColumn: "Id",
                onDelete: ReferentialAction.Restrict);

            migrationBuilder.AddForeignKey(
                name: "FK_SocialOrders_SocialProofs_CurrentProofId",
                table: "SocialOrders",
                column: "CurrentProofId",
                principalTable: "SocialProofs",
                principalColumn: "Id",
                onDelete: ReferentialAction.Restrict);

            migrationBuilder.AddForeignKey(
                name: "FK_SocialOrders_SocialProofs_DraftProofId",
                table: "SocialOrders",
                column: "DraftProofId",
                principalTable: "SocialProofs",
                principalColumn: "Id",
                onDelete: ReferentialAction.Restrict);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "FK_SocialProofs_SocialOrders_OrderId",
                table: "SocialProofs");

            migrationBuilder.DropTable(
                name: "SocialActions");

            migrationBuilder.DropTable(
                name: "SocialCourts");

            migrationBuilder.DropTable(
                name: "SocialOrders");

            migrationBuilder.DropTable(
                name: "SocialEvents");

            migrationBuilder.DropTable(
                name: "SocialProofs");
        }
    }
}
