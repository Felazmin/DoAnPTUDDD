using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace SportMatchAPI.Data.Migrations
{
    /// <inheritdoc />
    public partial class TournamentRegistrations : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "TournamentEvents",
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
                    table.PrimaryKey("PK_TournamentEvents", x => x.Id);
                    table.CheckConstraint("CK_TournamentEvent_Values", "[Minutes] BETWEEN 30 AND 240 AND [Minutes]%30=0 AND [Capacity] BETWEEN 1 AND 32 AND [Price] BETWEEN 10000 AND 1000000 AND [Price]%1000=0");
                    table.ForeignKey(
                        name: "FK_TournamentEvents_Venues_VenueId",
                        column: x => x.VenueId,
                        principalTable: "Venues",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "TournamentCourts",
                columns: table => new
                {
                    EventId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CourtId = table.Column<int>(type: "int", nullable: false),
                    BlockId = table.Column<Guid>(type: "uniqueidentifier", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_TournamentCourts", x => new { x.EventId, x.CourtId });
                    table.ForeignKey(
                        name: "FK_TournamentCourts_CourtBlocks_BlockId",
                        column: x => x.BlockId,
                        principalTable: "CourtBlocks",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_TournamentCourts_Courts_CourtId",
                        column: x => x.CourtId,
                        principalTable: "Courts",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_TournamentCourts_TournamentEvents_EventId",
                        column: x => x.EventId,
                        principalTable: "TournamentEvents",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "TournamentActions",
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
                    table.PrimaryKey("PK_TournamentActions", x => x.Id);
                    table.ForeignKey(
                        name: "FK_TournamentActions_Users_ActorId",
                        column: x => x.ActorId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "TournamentMatchActions",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    MatchId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    ActorId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Kind = table.Column<string>(type: "nvarchar(20)", maxLength: 20, nullable: false),
                    Hash = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    Note = table.Column<string>(type: "nvarchar(300)", maxLength: 300, nullable: false),
                    BeforeJson = table.Column<string>(type: "nvarchar(2000)", maxLength: 2000, nullable: false),
                    AfterJson = table.Column<string>(type: "nvarchar(2000)", maxLength: 2000, nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_TournamentMatchActions", x => x.Id);
                    table.ForeignKey(
                        name: "FK_TournamentMatchActions_Users_ActorId",
                        column: x => x.ActorId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "TournamentMatches",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    EventId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    First = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Second = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Start = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    CourtId = table.Column<int>(type: "int", nullable: false),
                    State = table.Column<string>(type: "nvarchar(16)", maxLength: 16, nullable: false),
                    FirstScore = table.Column<int>(type: "int", nullable: true),
                    SecondScore = table.Column<int>(type: "int", nullable: true),
                    Note = table.Column<string>(type: "nvarchar(300)", maxLength: 300, nullable: false),
                    CreateHash = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    Revision = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_TournamentMatches", x => x.Id);
                    table.CheckConstraint("CK_TournamentMatch_Values", "[First]<>[Second] AND [State] IN ('scheduled','completed','cancelled') AND (([State]='completed' AND [FirstScore] IS NOT NULL AND [SecondScore] IS NOT NULL AND [FirstScore] BETWEEN 0 AND 99 AND [SecondScore] BETWEEN 0 AND 99 AND [FirstScore]<>[SecondScore]) OR ([State]<>'completed' AND [FirstScore] IS NULL AND [SecondScore] IS NULL)) AND ([State]<>'cancelled' OR LEN([Note]) BETWEEN 5 AND 300)");
                    table.ForeignKey(
                        name: "FK_TournamentMatches_Courts_CourtId",
                        column: x => x.CourtId,
                        principalTable: "Courts",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_TournamentMatches_TournamentEvents_EventId",
                        column: x => x.EventId,
                        principalTable: "TournamentEvents",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "TournamentOrders",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    EventId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    CustomerId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    TeamName = table.Column<string>(type: "nvarchar(60)", maxLength: 60, nullable: false),
                    PartnerName = table.Column<string>(type: "nvarchar(60)", maxLength: 60, nullable: false),
                    BirthYear = table.Column<int>(type: "int", nullable: false),
                    Email = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    SkillLevel = table.Column<string>(type: "nvarchar(3)", maxLength: 3, nullable: false),
                    AcceptedTerms = table.Column<bool>(type: "bit", nullable: false),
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
                    table.PrimaryKey("PK_TournamentOrders", x => x.Id);
                    table.CheckConstraint("CK_TournamentOrder_State", "[PaymentState] IN ('awaiting_proof','pending','rejected','paid') AND [CancellationState] IN ('none','requested','rejected','approved','expired') AND (([CancelledAt] IS NULL AND [CancellationState] NOT IN ('approved','expired')) OR ([CancelledAt] IS NOT NULL AND [CancellationState] IN ('approved','expired'))) AND (([PaidAt] IS NULL AND [PaidBy] IS NULL AND [PaymentState]<>'paid') OR ([PaidAt] IS NOT NULL AND [PaidBy] IS NOT NULL AND [PaymentState]='paid')) AND ([CheckedInAt] IS NULL OR ([PaidAt] IS NOT NULL AND [CancelledAt] IS NULL)) AND ([RefundedAt] IS NULL OR ([PaidAt] IS NOT NULL AND [CancelledAt] IS NOT NULL AND [RefundedBy] IS NOT NULL AND [RefundAmount]>0 AND [RefundMethod] IN ('cash','transfer')))");
                    table.CheckConstraint("CK_TournamentOrder_Values", "[Quantity]=1 AND [UnitPrice] BETWEEN 10000 AND 1000000 AND [Total]=[UnitPrice] AND [BirthYear] BETWEEN 1900 AND 2100 AND [SkillLevel] IN ('3.0','3.5','4.0') AND [AcceptedTerms]=1 AND [RefundAmount] BETWEEN 0 AND [Total]");
                    table.ForeignKey(
                        name: "FK_TournamentOrders_TournamentEvents_EventId",
                        column: x => x.EventId,
                        principalTable: "TournamentEvents",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_TournamentOrders_Users_CheckedInBy",
                        column: x => x.CheckedInBy,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_TournamentOrders_Users_CustomerId",
                        column: x => x.CustomerId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_TournamentOrders_Users_PaidBy",
                        column: x => x.PaidBy,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_TournamentOrders_Users_RefundedBy",
                        column: x => x.RefundedBy,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "TournamentProofs",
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
                    table.PrimaryKey("PK_TournamentProofs", x => x.Id);
                    table.CheckConstraint("CK_TournamentProof_Size", "[Size] BETWEEN 1 AND 400000");
                    table.ForeignKey(
                        name: "FK_TournamentProofs_TournamentOrders_OrderId",
                        column: x => x.OrderId,
                        principalTable: "TournamentOrders",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateIndex(
                name: "IX_TournamentActions_ActorId",
                table: "TournamentActions",
                column: "ActorId");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentActions_OrderId",
                table: "TournamentActions",
                column: "OrderId");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentCourts_BlockId",
                table: "TournamentCourts",
                column: "BlockId");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentCourts_CourtId",
                table: "TournamentCourts",
                column: "CourtId");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentEvents_VenueId_Start",
                table: "TournamentEvents",
                columns: new[] { "VenueId", "Start" });

            migrationBuilder.CreateIndex(
                name: "IX_TournamentMatchActions_ActorId",
                table: "TournamentMatchActions",
                column: "ActorId");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentMatchActions_MatchId",
                table: "TournamentMatchActions",
                column: "MatchId");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentMatches_CourtId_Start",
                table: "TournamentMatches",
                columns: new[] { "CourtId", "Start" });

            migrationBuilder.CreateIndex(
                name: "IX_TournamentMatches_EventId_Start",
                table: "TournamentMatches",
                columns: new[] { "EventId", "Start" });

            migrationBuilder.CreateIndex(
                name: "IX_TournamentMatches_First",
                table: "TournamentMatches",
                column: "First");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentMatches_Second",
                table: "TournamentMatches",
                column: "Second");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentOrders_CheckedInBy",
                table: "TournamentOrders",
                column: "CheckedInBy");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentOrders_CurrentProofId",
                table: "TournamentOrders",
                column: "CurrentProofId");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentOrders_CustomerId_CreatedAt",
                table: "TournamentOrders",
                columns: new[] { "CustomerId", "CreatedAt" });

            migrationBuilder.CreateIndex(
                name: "IX_TournamentOrders_DraftProofId",
                table: "TournamentOrders",
                column: "DraftProofId");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentOrders_EventId_CustomerId",
                table: "TournamentOrders",
                columns: new[] { "EventId", "CustomerId" },
                unique: true,
                filter: "[CancelledAt] IS NULL");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentOrders_EventId_Deadline",
                table: "TournamentOrders",
                columns: new[] { "EventId", "Deadline" });

            migrationBuilder.CreateIndex(
                name: "IX_TournamentOrders_PaidBy",
                table: "TournamentOrders",
                column: "PaidBy");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentOrders_RefundedBy",
                table: "TournamentOrders",
                column: "RefundedBy");

            migrationBuilder.CreateIndex(
                name: "IX_TournamentProofs_OrderId",
                table: "TournamentProofs",
                column: "OrderId");

            migrationBuilder.AddForeignKey(
                name: "FK_TournamentActions_TournamentOrders_OrderId",
                table: "TournamentActions",
                column: "OrderId",
                principalTable: "TournamentOrders",
                principalColumn: "Id",
                onDelete: ReferentialAction.Restrict);

            migrationBuilder.AddForeignKey(
                name: "FK_TournamentMatchActions_TournamentMatches_MatchId",
                table: "TournamentMatchActions",
                column: "MatchId",
                principalTable: "TournamentMatches",
                principalColumn: "Id",
                onDelete: ReferentialAction.Restrict);

            migrationBuilder.AddForeignKey(
                name: "FK_TournamentMatches_TournamentOrders_First",
                table: "TournamentMatches",
                column: "First",
                principalTable: "TournamentOrders",
                principalColumn: "Id",
                onDelete: ReferentialAction.Restrict);

            migrationBuilder.AddForeignKey(
                name: "FK_TournamentMatches_TournamentOrders_Second",
                table: "TournamentMatches",
                column: "Second",
                principalTable: "TournamentOrders",
                principalColumn: "Id",
                onDelete: ReferentialAction.Restrict);

            migrationBuilder.AddForeignKey(
                name: "FK_TournamentOrders_TournamentProofs_CurrentProofId",
                table: "TournamentOrders",
                column: "CurrentProofId",
                principalTable: "TournamentProofs",
                principalColumn: "Id",
                onDelete: ReferentialAction.Restrict);

            migrationBuilder.AddForeignKey(
                name: "FK_TournamentOrders_TournamentProofs_DraftProofId",
                table: "TournamentOrders",
                column: "DraftProofId",
                principalTable: "TournamentProofs",
                principalColumn: "Id",
                onDelete: ReferentialAction.Restrict);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "FK_TournamentProofs_TournamentOrders_OrderId",
                table: "TournamentProofs");

            migrationBuilder.DropTable(
                name: "TournamentActions");

            migrationBuilder.DropTable(
                name: "TournamentCourts");

            migrationBuilder.DropTable(
                name: "TournamentMatchActions");

            migrationBuilder.DropTable(
                name: "TournamentMatches");

            migrationBuilder.DropTable(
                name: "TournamentOrders");

            migrationBuilder.DropTable(
                name: "TournamentEvents");

            migrationBuilder.DropTable(
                name: "TournamentProofs");
        }
    }
}
