using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace SportMatchAPI.Data.Migrations
{
    /// <inheritdoc />
    public partial class CommunicationStep8 : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.CreateTable(
                name: "CommunicationAction",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    ActorId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Operation = table.Column<string>(type: "nvarchar(200)", maxLength: 200, nullable: false),
                    Hash = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    Response = table.Column<string>(type: "nvarchar(max)", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_CommunicationAction", x => x.Id);
                    table.ForeignKey(
                        name: "FK_CommunicationAction_Users_ActorId",
                        column: x => x.ActorId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "CommunicationPreference",
                columns: table => new
                {
                    UserId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    ReminderEnabled = table.Column<bool>(type: "bit", nullable: false),
                    ReminderMinutes = table.Column<int>(type: "int", nullable: false),
                    Revision = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_CommunicationPreference", x => x.UserId);
                    table.CheckConstraint("CK_ReminderMinutes", "[ReminderMinutes] IN (1,15,30,60)");
                    table.ForeignKey(
                        name: "FK_CommunicationPreference_Users_UserId",
                        column: x => x.UserId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "DirectConversation",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    UserA = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    UserB = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    UpdatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    ReadA = table.Column<long>(type: "bigint", nullable: false),
                    ReadB = table.Column<long>(type: "bigint", nullable: false),
                    Revision = table.Column<byte[]>(type: "rowversion", rowVersion: true, nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_DirectConversation", x => x.Id);
                    table.CheckConstraint("CK_DirectPair", "[UserA]<>[UserB]");
                    table.ForeignKey(
                        name: "FK_DirectConversation_Users_UserA",
                        column: x => x.UserA,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_DirectConversation_Users_UserB",
                        column: x => x.UserB,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "UserNotice",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Sequence = table.Column<long>(type: "bigint", nullable: false)
                        .Annotation("SqlServer:Identity", "1, 1"),
                    RecipientId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    EventKey = table.Column<string>(type: "nvarchar(180)", maxLength: 180, nullable: false),
                    ReferenceKind = table.Column<string>(type: "nvarchar(40)", maxLength: 40, nullable: false),
                    Kind = table.Column<string>(type: "nvarchar(60)", maxLength: 60, nullable: false),
                    ReferenceId = table.Column<string>(type: "nvarchar(80)", maxLength: 80, nullable: false),
                    Title = table.Column<string>(type: "nvarchar(150)", maxLength: 150, nullable: false),
                    Message = table.Column<string>(type: "nvarchar(2000)", maxLength: 2000, nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    ReadAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true),
                    DeletedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_UserNotice", x => x.Id);
                    table.ForeignKey(
                        name: "FK_UserNotice_Users_RecipientId",
                        column: x => x.RecipientId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "VenueFavorite",
                columns: table => new
                {
                    UserId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    VenueId = table.Column<string>(type: "nvarchar(80)", maxLength: 80, nullable: false),
                    CreatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_VenueFavorite", x => new { x.UserId, x.VenueId });
                    table.ForeignKey(
                        name: "FK_VenueFavorite_Users_UserId",
                        column: x => x.UserId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "ChatFile",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    OwnerId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    ConversationId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    FileName = table.Column<string>(type: "nvarchar(120)", maxLength: 120, nullable: false),
                    Kind = table.Column<string>(type: "nvarchar(10)", maxLength: 10, nullable: false),
                    Hash = table.Column<string>(type: "nvarchar(64)", maxLength: 64, nullable: false),
                    ContentType = table.Column<string>(type: "nvarchar(32)", maxLength: 32, nullable: false),
                    Bytes = table.Column<int>(type: "int", nullable: false),
                    DurationMillis = table.Column<int>(type: "int", nullable: true),
                    CreatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_ChatFile", x => x.Id);
                    table.CheckConstraint("CK_ChatFile", "([Kind]='image' AND [Bytes] BETWEEN 1 AND 400000 AND [DurationMillis] IS NULL AND [ContentType] IN ('image/png','image/jpeg')) OR ([Kind]='voice' AND [Bytes] BETWEEN 44 AND 700000 AND [DurationMillis] BETWEEN 500 AND 21000 AND [ContentType]='audio/wav')");
                    table.ForeignKey(
                        name: "FK_ChatFile_DirectConversation_ConversationId",
                        column: x => x.ConversationId,
                        principalTable: "DirectConversation",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_ChatFile_Users_OwnerId",
                        column: x => x.OwnerId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateTable(
                name: "DirectMessage",
                columns: table => new
                {
                    Id = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Sequence = table.Column<long>(type: "bigint", nullable: false)
                        .Annotation("SqlServer:Identity", "1, 1"),
                    ConversationId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    SenderId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    ReceiverId = table.Column<Guid>(type: "uniqueidentifier", nullable: false),
                    Text = table.Column<string>(type: "nvarchar(2000)", maxLength: 2000, nullable: false),
                    FileId = table.Column<Guid>(type: "uniqueidentifier", nullable: true),
                    CreatedAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: false),
                    ReadAt = table.Column<DateTimeOffset>(type: "datetimeoffset", nullable: true)
                },
                constraints: table =>
                {
                    table.PrimaryKey("PK_DirectMessage", x => x.Id);
                    table.CheckConstraint("CK_DirectMessage", "[SenderId]<>[ReceiverId] AND (LEN([Text]) BETWEEN 1 AND 2000 OR [FileId] IS NOT NULL)");
                    table.ForeignKey(
                        name: "FK_DirectMessage_ChatFile_FileId",
                        column: x => x.FileId,
                        principalTable: "ChatFile",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_DirectMessage_DirectConversation_ConversationId",
                        column: x => x.ConversationId,
                        principalTable: "DirectConversation",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_DirectMessage_Users_ReceiverId",
                        column: x => x.ReceiverId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                    table.ForeignKey(
                        name: "FK_DirectMessage_Users_SenderId",
                        column: x => x.SenderId,
                        principalTable: "Users",
                        principalColumn: "Id",
                        onDelete: ReferentialAction.Restrict);
                });

            migrationBuilder.CreateIndex(
                name: "IX_ChatFile_ConversationId",
                table: "ChatFile",
                column: "ConversationId");

            migrationBuilder.CreateIndex(
                name: "IX_ChatFile_OwnerId_Kind",
                table: "ChatFile",
                columns: new[] { "OwnerId", "Kind" });

            migrationBuilder.CreateIndex(
                name: "IX_CommunicationAction_ActorId",
                table: "CommunicationAction",
                column: "ActorId");

            migrationBuilder.CreateIndex(
                name: "IX_DirectConversation_UserA_UserB",
                table: "DirectConversation",
                columns: new[] { "UserA", "UserB" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_DirectConversation_UserB",
                table: "DirectConversation",
                column: "UserB");

            migrationBuilder.CreateIndex(
                name: "IX_DirectMessage_ConversationId_Sequence",
                table: "DirectMessage",
                columns: new[] { "ConversationId", "Sequence" });

            migrationBuilder.CreateIndex(
                name: "IX_DirectMessage_FileId",
                table: "DirectMessage",
                column: "FileId",
                unique: true,
                filter: "[FileId] IS NOT NULL");

            migrationBuilder.CreateIndex(
                name: "IX_DirectMessage_ReceiverId_ReadAt",
                table: "DirectMessage",
                columns: new[] { "ReceiverId", "ReadAt" });

            migrationBuilder.CreateIndex(
                name: "IX_DirectMessage_SenderId",
                table: "DirectMessage",
                column: "SenderId");

            migrationBuilder.CreateIndex(
                name: "IX_DirectMessage_Sequence",
                table: "DirectMessage",
                column: "Sequence",
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_UserNotice_RecipientId_DeletedAt_Id",
                table: "UserNotice",
                columns: new[] { "RecipientId", "DeletedAt", "Id" });

            migrationBuilder.CreateIndex(
                name: "IX_UserNotice_RecipientId_EventKey",
                table: "UserNotice",
                columns: new[] { "RecipientId", "EventKey" },
                unique: true);

            migrationBuilder.CreateIndex(
                name: "IX_UserNotice_Sequence",
                table: "UserNotice",
                column: "Sequence",
                unique: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropTable(
                name: "CommunicationAction");

            migrationBuilder.DropTable(
                name: "CommunicationPreference");

            migrationBuilder.DropTable(
                name: "DirectMessage");

            migrationBuilder.DropTable(
                name: "UserNotice");

            migrationBuilder.DropTable(
                name: "VenueFavorite");

            migrationBuilder.DropTable(
                name: "ChatFile");

            migrationBuilder.DropTable(
                name: "DirectConversation");
        }
    }
}
