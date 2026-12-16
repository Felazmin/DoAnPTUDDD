using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace SportMatchAPI.Data.Migrations
{
    /// <inheritdoc />
    public partial class BookingCancellation : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<int>(
                name: "CancelEarlyPercent",
                table: "Venues",
                type: "int",
                nullable: false,
                defaultValue: 95);

            migrationBuilder.AddColumn<int>(
                name: "CancelLatePercent",
                table: "Venues",
                type: "int",
                nullable: false,
                defaultValue: 50);

            migrationBuilder.AddColumn<int>(
                name: "CancelMinimumHours",
                table: "Venues",
                type: "int",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.AddColumn<int>(
                name: "CancelThresholdHours",
                table: "Venues",
                type: "int",
                nullable: false,
                defaultValue: 2);

            migrationBuilder.AddColumn<int>(
                name: "CancelEarlyPercent",
                table: "Bookings",
                type: "int",
                nullable: false,
                defaultValue: 95);

            migrationBuilder.AddColumn<int>(
                name: "CancelLatePercent",
                table: "Bookings",
                type: "int",
                nullable: false,
                defaultValue: 50);

            migrationBuilder.AddColumn<int>(
                name: "CancelMinimumHours",
                table: "Bookings",
                type: "int",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.AddColumn<int>(
                name: "CancelThresholdHours",
                table: "Bookings",
                type: "int",
                nullable: false,
                defaultValue: 2);

            migrationBuilder.AddColumn<Guid>(
                name: "CancellationDecisionId",
                table: "Bookings",
                type: "uniqueidentifier",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "CancellationReason",
                table: "Bookings",
                type: "nvarchar(300)",
                maxLength: 300,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<Guid>(
                name: "CancellationRequestId",
                table: "Bookings",
                type: "uniqueidentifier",
                nullable: true);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "CancellationRequestedAt",
                table: "Bookings",
                type: "datetimeoffset",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "CancellationReviewNote",
                table: "Bookings",
                type: "nvarchar(300)",
                maxLength: 300,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "CancellationReviewedAt",
                table: "Bookings",
                type: "datetimeoffset",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "CancellationReviewedBy",
                table: "Bookings",
                type: "uniqueidentifier",
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "CancellationState",
                table: "Bookings",
                type: "nvarchar(16)",
                maxLength: 16,
                nullable: false,
                defaultValue: "none");

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "CancelledAt",
                table: "Bookings",
                type: "datetimeoffset",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "RefundAmount",
                table: "Bookings",
                type: "int",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.AddColumn<string>(
                name: "RefundMethod",
                table: "Bookings",
                type: "nvarchar(16)",
                maxLength: 16,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<string>(
                name: "RefundReference",
                table: "Bookings",
                type: "nvarchar(100)",
                maxLength: 100,
                nullable: false,
                defaultValue: "");

            migrationBuilder.AddColumn<Guid>(
                name: "RefundRequestId",
                table: "Bookings",
                type: "uniqueidentifier",
                nullable: true);

            migrationBuilder.AddColumn<DateTimeOffset>(
                name: "RefundedAt",
                table: "Bookings",
                type: "datetimeoffset",
                nullable: true);

            migrationBuilder.AddColumn<Guid>(
                name: "RefundedBy",
                table: "Bookings",
                type: "uniqueidentifier",
                nullable: true);

            migrationBuilder.AddCheckConstraint(
                name: "CK_Venue_CancelPolicy",
                table: "Venues",
                sql: "[CancelThresholdHours] BETWEEN 1 AND 168 AND [CancelMinimumHours] BETWEEN 0 AND [CancelThresholdHours] AND [CancelEarlyPercent] BETWEEN 0 AND 100 AND [CancelLatePercent] BETWEEN 0 AND [CancelEarlyPercent]");

            migrationBuilder.AddCheckConstraint(
                name: "CK_Booking_Cancellation",
                table: "Bookings",
                sql: "[CancellationState] IN ('none','requested','rejected','approved') AND (([CancelledAt] IS NULL AND [CancellationState] <> 'approved') OR ([CancelledAt] IS NOT NULL AND [CancellationState] = 'approved'))");

            migrationBuilder.AddCheckConstraint(
                name: "CK_Booking_CancelPolicy",
                table: "Bookings",
                sql: "[CancelThresholdHours] BETWEEN 1 AND 168 AND [CancelMinimumHours] BETWEEN 0 AND [CancelThresholdHours] AND [CancelEarlyPercent] BETWEEN 0 AND 100 AND [CancelLatePercent] BETWEEN 0 AND [CancelEarlyPercent]");

            migrationBuilder.AddCheckConstraint(
                name: "CK_Booking_Refund",
                table: "Bookings",
                sql: "[RefundAmount] BETWEEN 0 AND [Total] AND ([RefundedAt] IS NULL OR ([CancelledAt] IS NOT NULL AND [PaidAt] IS NOT NULL AND [RefundAmount] > 0 AND [RefundedBy] IS NOT NULL AND [RefundMethod] IN ('cash','transfer')))");
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropCheckConstraint(
                name: "CK_Venue_CancelPolicy",
                table: "Venues");

            migrationBuilder.DropCheckConstraint(
                name: "CK_Booking_Cancellation",
                table: "Bookings");

            migrationBuilder.DropCheckConstraint(
                name: "CK_Booking_CancelPolicy",
                table: "Bookings");

            migrationBuilder.DropCheckConstraint(
                name: "CK_Booking_Refund",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "CancelEarlyPercent",
                table: "Venues");

            migrationBuilder.DropColumn(
                name: "CancelLatePercent",
                table: "Venues");

            migrationBuilder.DropColumn(
                name: "CancelMinimumHours",
                table: "Venues");

            migrationBuilder.DropColumn(
                name: "CancelThresholdHours",
                table: "Venues");

            migrationBuilder.DropColumn(
                name: "CancelEarlyPercent",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "CancelLatePercent",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "CancelMinimumHours",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "CancelThresholdHours",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "CancellationDecisionId",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "CancellationReason",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "CancellationRequestId",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "CancellationRequestedAt",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "CancellationReviewNote",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "CancellationReviewedAt",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "CancellationReviewedBy",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "CancellationState",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "CancelledAt",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "RefundAmount",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "RefundMethod",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "RefundReference",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "RefundRequestId",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "RefundedAt",
                table: "Bookings");

            migrationBuilder.DropColumn(
                name: "RefundedBy",
                table: "Bookings");
        }
    }
}
