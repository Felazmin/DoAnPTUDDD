USE [SportMatchDb];
GO
IF OBJECT_ID(N'[__EFMigrationsHistory]') IS NULL
BEGIN
    CREATE TABLE [__EFMigrationsHistory] (
        [MigrationId] nvarchar(150) NOT NULL,
        [ProductVersion] nvarchar(32) NOT NULL,
        CONSTRAINT [PK___EFMigrationsHistory] PRIMARY KEY ([MigrationId])
    );
END;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    CREATE TABLE [Users] (
        [Id] uniqueidentifier NOT NULL,
        [Identifier] nvarchar(160) NOT NULL,
        [Phone] nvarchar(20) NULL,
        [DisplayName] nvarchar(100) NOT NULL,
        [PasswordHash] nvarchar(512) NOT NULL,
        [Role] nvarchar(16) NOT NULL,
        [Active] bit NOT NULL,
        CONSTRAINT [PK_Users] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_User_Role] CHECK ([Role] IN ('customer','owner'))
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    CREATE TABLE [Venues] (
        [Id] nvarchar(80) NOT NULL,
        [Name] nvarchar(200) NOT NULL,
        [OwnerId] uniqueidentifier NOT NULL,
        [OpenHour] int NOT NULL,
        [CloseHour] int NOT NULL,
        CONSTRAINT [PK_Venues] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_Venue_Hours] CHECK ([OpenHour] >= 0 AND [CloseHour] <= 24 AND [OpenHour] < [CloseHour]),
        CONSTRAINT [FK_Venues_Users_OwnerId] FOREIGN KEY ([OwnerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    CREATE TABLE [Courts] (
        [Id] int NOT NULL IDENTITY,
        [VenueId] nvarchar(80) NOT NULL,
        [Name] nvarchar(100) NOT NULL,
        [PricePerHour] int NOT NULL,
        [Active] bit NOT NULL,
        CONSTRAINT [PK_Courts] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_Court_Price] CHECK ([PricePerHour] > 0),
        CONSTRAINT [FK_Courts_Venues_VenueId] FOREIGN KEY ([VenueId]) REFERENCES [Venues] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    CREATE TABLE [Bookings] (
        [Id] uniqueidentifier NOT NULL,
        [CustomerId] uniqueidentifier NOT NULL,
        [RequestId] uniqueidentifier NOT NULL,
        [CourtId] int NOT NULL,
        [Date] date NOT NULL,
        [StartHour] int NOT NULL,
        [Hours] int NOT NULL,
        [HourlyPrice] int NOT NULL,
        [Total] int NOT NULL,
        [ContactName] nvarchar(60) NOT NULL,
        [ContactPhone] nvarchar(10) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [PaidAt] datetimeoffset NULL,
        [PaidBy] uniqueidentifier NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_Bookings] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_Booking_Paid] CHECK (([PaidAt] IS NULL AND [PaidBy] IS NULL) OR ([PaidAt] IS NOT NULL AND [PaidBy] IS NOT NULL)),
        CONSTRAINT [CK_Booking_Time] CHECK ([StartHour] >= 0 AND [Hours] BETWEEN 1 AND 4 AND [StartHour] + [Hours] <= 24),
        CONSTRAINT [CK_Booking_Total] CHECK ([HourlyPrice] > 0 AND [Total] = [HourlyPrice] * [Hours]),
        CONSTRAINT [FK_Bookings_Courts_CourtId] FOREIGN KEY ([CourtId]) REFERENCES [Courts] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_Bookings_Users_CustomerId] FOREIGN KEY ([CustomerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_Bookings_Users_PaidBy] FOREIGN KEY ([PaidBy]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    CREATE TABLE [BookingSlots] (
        [CourtId] int NOT NULL,
        [Date] date NOT NULL,
        [Hour] int NOT NULL,
        [BookingId] uniqueidentifier NOT NULL,
        CONSTRAINT [PK_BookingSlots] PRIMARY KEY ([CourtId], [Date], [Hour]),
        CONSTRAINT [CK_Slot_Hour] CHECK ([Hour] BETWEEN 0 AND 23),
        CONSTRAINT [FK_BookingSlots_Bookings_BookingId] FOREIGN KEY ([BookingId]) REFERENCES [Bookings] ([Id]) ON DELETE CASCADE,
        CONSTRAINT [FK_BookingSlots_Courts_CourtId] FOREIGN KEY ([CourtId]) REFERENCES [Courts] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    CREATE INDEX [IX_Bookings_CourtId] ON [Bookings] ([CourtId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    CREATE UNIQUE INDEX [IX_Bookings_CustomerId_RequestId] ON [Bookings] ([CustomerId], [RequestId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    CREATE INDEX [IX_Bookings_PaidBy] ON [Bookings] ([PaidBy]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    CREATE INDEX [IX_BookingSlots_BookingId] ON [BookingSlots] ([BookingId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    CREATE INDEX [IX_Courts_VenueId] ON [Courts] ([VenueId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    CREATE UNIQUE INDEX [IX_Users_Identifier] ON [Users] ([Identifier]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_Users_Phone] ON [Users] ([Phone]) WHERE [Phone] IS NOT NULL');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    CREATE INDEX [IX_Venues_OwnerId] ON [Venues] ([OwnerId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261117181220_InitialOnlineBooking'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261117181220_InitialOnlineBooking', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    ALTER TABLE [Bookings] DROP CONSTRAINT [CK_Booking_Total];
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    ALTER TABLE [Venues] ADD [Active] bit NOT NULL DEFAULT CAST(0 AS bit);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    ALTER TABLE [Venues] ADD [Address] nvarchar(400) NOT NULL DEFAULT N'';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    ALTER TABLE [Venues] ADD [Phone] nvarchar(10) NOT NULL DEFAULT N'';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    ALTER TABLE [Venues] ADD [Revision] rowversion NOT NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    ALTER TABLE [Venues] ADD [Sport] nvarchar(40) NOT NULL DEFAULT N'';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    ALTER TABLE [Courts] ADD [Revision] rowversion NOT NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    ALTER TABLE [Bookings] ADD [HourlyRatesJson] nvarchar(100) NOT NULL DEFAULT N'';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    CREATE TABLE [CourtBlocks] (
        [Id] uniqueidentifier NOT NULL,
        [CourtId] int NOT NULL,
        [Date] date NOT NULL,
        [StartHour] int NOT NULL,
        [Hours] int NOT NULL,
        [Reason] nvarchar(300) NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_CourtBlocks] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_Block_Time] CHECK ([StartHour] >= 0 AND [Hours] BETWEEN 1 AND 24 AND [StartHour] + [Hours] <= 24),
        CONSTRAINT [FK_CourtBlocks_Courts_CourtId] FOREIGN KEY ([CourtId]) REFERENCES [Courts] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    CREATE TABLE [PriceBands] (
        [Id] int NOT NULL IDENTITY,
        [CourtId] int NOT NULL,
        [Weekday] int NOT NULL,
        [FromHour] int NOT NULL,
        [ToHour] int NOT NULL,
        [FromDate] date NOT NULL,
        [ToDate] date NOT NULL,
        [Price] int NOT NULL,
        CONSTRAINT [PK_PriceBands] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_Band_Values] CHECK ([Weekday] BETWEEN 1 AND 7 AND [FromHour] >= 0 AND [ToHour] <= 24 AND [FromHour] < [ToHour] AND [FromDate] <= [ToDate] AND [Price] BETWEEN 10000 AND 1000000 AND [Price] % 1000 = 0),
        CONSTRAINT [FK_PriceBands_Courts_CourtId] FOREIGN KEY ([CourtId]) REFERENCES [Courts] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    EXEC(N'ALTER TABLE [Bookings] ADD CONSTRAINT [CK_Booking_Total] CHECK ([HourlyPrice] > 0 AND [Total] > 0)');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    CREATE INDEX [IX_CourtBlocks_CourtId_Date] ON [CourtBlocks] ([CourtId], [Date]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    CREATE INDEX [IX_PriceBands_CourtId_Weekday] ON [PriceBands] ([CourtId], [Weekday]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123152243_VenueManagement'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261123152243_VenueManagement', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123160000_LegacyVenueBackfill'
)
BEGIN
    UPDATE Venues SET Name=N'Sân Cầu Lông Đại Học Công Thương',
        Address=N'73/1 Nguyễn Đỗ Cung, Tây Thạnh, TP.HCM',
        Phone='0901234567', Sport=N'Cầu lông', Active=1
    WHERE Id='cong-thuong-api' AND Address='';
    UPDATE Venues SET Sport=N'Cầu lông' WHERE Sport='';
    UPDATE Bookings SET HourlyRatesJson = '[' +
        REPLICATE(CONVERT(varchar(12), HourlyPrice) + ',', Hours-1) +
        CONVERT(varchar(12), HourlyPrice) + ']'
    WHERE ISJSON(HourlyRatesJson)<>1 OR HourlyRatesJson='[]';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261123160000_LegacyVenueBackfill'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261123160000_LegacyVenueBackfill', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Venues] ADD [CancelEarlyPercent] int NOT NULL DEFAULT 95;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Venues] ADD [CancelLatePercent] int NOT NULL DEFAULT 50;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Venues] ADD [CancelMinimumHours] int NOT NULL DEFAULT 0;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Venues] ADD [CancelThresholdHours] int NOT NULL DEFAULT 2;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [CancelEarlyPercent] int NOT NULL DEFAULT 95;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [CancelLatePercent] int NOT NULL DEFAULT 50;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [CancelMinimumHours] int NOT NULL DEFAULT 0;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [CancelThresholdHours] int NOT NULL DEFAULT 2;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [CancellationDecisionId] uniqueidentifier NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [CancellationReason] nvarchar(300) NOT NULL DEFAULT N'';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [CancellationRequestId] uniqueidentifier NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [CancellationRequestedAt] datetimeoffset NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [CancellationReviewNote] nvarchar(300) NOT NULL DEFAULT N'';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [CancellationReviewedAt] datetimeoffset NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [CancellationReviewedBy] uniqueidentifier NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [CancellationState] nvarchar(16) NOT NULL DEFAULT N'none';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [CancelledAt] datetimeoffset NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [RefundAmount] int NOT NULL DEFAULT 0;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [RefundMethod] nvarchar(16) NOT NULL DEFAULT N'';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [RefundReference] nvarchar(100) NOT NULL DEFAULT N'';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [RefundRequestId] uniqueidentifier NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [RefundedAt] datetimeoffset NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    ALTER TABLE [Bookings] ADD [RefundedBy] uniqueidentifier NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    EXEC(N'ALTER TABLE [Venues] ADD CONSTRAINT [CK_Venue_CancelPolicy] CHECK ([CancelThresholdHours] BETWEEN 1 AND 168 AND [CancelMinimumHours] BETWEEN 0 AND [CancelThresholdHours] AND [CancelEarlyPercent] BETWEEN 0 AND 100 AND [CancelLatePercent] BETWEEN 0 AND [CancelEarlyPercent])');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    EXEC(N'ALTER TABLE [Bookings] ADD CONSTRAINT [CK_Booking_Cancellation] CHECK ([CancellationState] IN (''none'',''requested'',''rejected'',''approved'') AND (([CancelledAt] IS NULL AND [CancellationState] <> ''approved'') OR ([CancelledAt] IS NOT NULL AND [CancellationState] = ''approved'')))');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    EXEC(N'ALTER TABLE [Bookings] ADD CONSTRAINT [CK_Booking_CancelPolicy] CHECK ([CancelThresholdHours] BETWEEN 1 AND 168 AND [CancelMinimumHours] BETWEEN 0 AND [CancelThresholdHours] AND [CancelEarlyPercent] BETWEEN 0 AND 100 AND [CancelLatePercent] BETWEEN 0 AND [CancelEarlyPercent])');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    EXEC(N'ALTER TABLE [Bookings] ADD CONSTRAINT [CK_Booking_Refund] CHECK ([RefundAmount] BETWEEN 0 AND [Total] AND ([RefundedAt] IS NULL OR ([CancelledAt] IS NOT NULL AND [PaidAt] IS NOT NULL AND [RefundAmount] > 0 AND [RefundedBy] IS NOT NULL AND [RefundMethod] IN (''cash'',''transfer''))))');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124124856_BookingCancellation'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261124124856_BookingCancellation', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    ALTER TABLE [Users] DROP CONSTRAINT [CK_User_Role];
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    ALTER TABLE [Users] ADD [SecurityVersion] int NOT NULL DEFAULT 0;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    ALTER TABLE [Bookings] ADD [Attendance] nvarchar(16) NOT NULL DEFAULT N'pending';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    ALTER TABLE [Bookings] ADD [AttendanceAt] datetimeoffset NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    ALTER TABLE [Bookings] ADD [AttendanceBy] uniqueidentifier NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    CREATE TABLE [StaffProfiles] (
        [UserId] uniqueidentifier NOT NULL,
        [OwnerId] uniqueidentifier NOT NULL,
        [Position] nvarchar(80) NOT NULL,
        [Schedule] bit NOT NULL,
        [Attendance] bit NOT NULL,
        [Onsite] bit NOT NULL,
        [Refund] bit NOT NULL,
        [Reports] bit NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_StaffProfiles] PRIMARY KEY ([UserId]),
        CONSTRAINT [CK_Staff_Permissions] CHECK ([Schedule]=1 OR ([Attendance]=0 AND [Onsite]=0 AND [Refund]=0 AND [Reports]=0)),
        CONSTRAINT [FK_StaffProfiles_Users_OwnerId] FOREIGN KEY ([OwnerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_StaffProfiles_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    CREATE TABLE [StaffShifts] (
        [Id] uniqueidentifier NOT NULL,
        [UserId] uniqueidentifier NOT NULL,
        [VenueId] nvarchar(80) NOT NULL,
        [Start] datetimeoffset NOT NULL,
        [Hours] int NOT NULL,
        [Cancelled] bit NOT NULL,
        [Note] nvarchar(300) NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_StaffShifts] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_Shift_Hours] CHECK ([Hours] BETWEEN 1 AND 12),
        CONSTRAINT [FK_StaffShifts_StaffProfiles_UserId] FOREIGN KEY ([UserId]) REFERENCES [StaffProfiles] ([UserId]) ON DELETE NO ACTION,
        CONSTRAINT [FK_StaffShifts_Venues_VenueId] FOREIGN KEY ([VenueId]) REFERENCES [Venues] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    CREATE TABLE [StaffVenues] (
        [UserId] uniqueidentifier NOT NULL,
        [VenueId] nvarchar(80) NOT NULL,
        CONSTRAINT [PK_StaffVenues] PRIMARY KEY ([UserId], [VenueId]),
        CONSTRAINT [FK_StaffVenues_StaffProfiles_UserId] FOREIGN KEY ([UserId]) REFERENCES [StaffProfiles] ([UserId]) ON DELETE NO ACTION,
        CONSTRAINT [FK_StaffVenues_Venues_VenueId] FOREIGN KEY ([VenueId]) REFERENCES [Venues] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    EXEC(N'ALTER TABLE [Users] ADD CONSTRAINT [CK_User_Role] CHECK ([Role] IN (''customer'',''owner'',''employee''))');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    EXEC(N'ALTER TABLE [Bookings] ADD CONSTRAINT [CK_Booking_Attendance] CHECK ([Attendance] IN (''pending'',''checked_in'',''completed'',''absent''))');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    CREATE INDEX [IX_StaffProfiles_OwnerId] ON [StaffProfiles] ([OwnerId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    CREATE INDEX [IX_StaffShifts_UserId_Start] ON [StaffShifts] ([UserId], [Start]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    CREATE INDEX [IX_StaffShifts_VenueId] ON [StaffShifts] ([VenueId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    CREATE INDEX [IX_StaffVenues_VenueId] ON [StaffVenues] ([VenueId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124151759_StaffPermissionsAndRevenue'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261124151759_StaffPermissionsAndRevenue', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160642_AccountLifecycle'
)
BEGIN
    ALTER TABLE [Users] ADD [BirthYear] int NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160642_AccountLifecycle'
)
BEGIN
    ALTER TABLE [Users] ADD [Email] nvarchar(160) NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160642_AccountLifecycle'
)
BEGIN
    ALTER TABLE [Users] ADD [LastResetCodeHash] nvarchar(64) NOT NULL DEFAULT N'';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160642_AccountLifecycle'
)
BEGIN
    ALTER TABLE [Users] ADD [LastResetRequestId] uniqueidentifier NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160642_AccountLifecycle'
)
BEGIN
    ALTER TABLE [Users] ADD [RecoveryFailures] int NOT NULL DEFAULT 0;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160642_AccountLifecycle'
)
BEGIN
    ALTER TABLE [Users] ADD [RecoveryHash] nvarchar(64) NOT NULL DEFAULT N'';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160642_AccountLifecycle'
)
BEGIN
    ALTER TABLE [Users] ADD [RecoveryLockedUntil] datetimeoffset NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160642_AccountLifecycle'
)
BEGIN
    ALTER TABLE [Users] ADD [RegisteredAt] datetimeoffset NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160642_AccountLifecycle'
)
BEGIN
    ALTER TABLE [Users] ADD [Revision] rowversion NOT NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160642_AccountLifecycle'
)
BEGIN
    UPDATE [Users] SET [Email]=LOWER([Identifier]) WHERE [Identifier] LIKE '%@%' AND [Email] IS NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160642_AccountLifecycle'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_Users_Email] ON [Users] ([Email]) WHERE [Email] IS NOT NULL');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160642_AccountLifecycle'
)
BEGIN
    EXEC(N'ALTER TABLE [Users] ADD CONSTRAINT [CK_User_Profile] CHECK (([BirthYear] IS NULL OR [BirthYear] BETWEEN 1900 AND 2100) AND [RecoveryFailures] BETWEEN 0 AND 5)');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124160642_AccountLifecycle'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261124160642_AccountLifecycle', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124164432_MediaFiles'
)
BEGIN
    ALTER TABLE [Venues] ADD [CoverFileId] uniqueidentifier NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124164432_MediaFiles'
)
BEGIN
    ALTER TABLE [Users] ADD [AvatarFileId] uniqueidentifier NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124164432_MediaFiles'
)
BEGIN
    CREATE TABLE [MediaFiles] (
        [Id] uniqueidentifier NOT NULL,
        [OwnerId] uniqueidentifier NOT NULL,
        [VenueId] nvarchar(80) NULL,
        [Kind] nvarchar(20) NOT NULL,
        [FileName] nvarchar(120) NOT NULL,
        [ContentType] nvarchar(40) NOT NULL,
        [Hash] nvarchar(64) NOT NULL,
        [Bytes] bigint NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [DeletedAt] datetimeoffset NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_MediaFiles] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_Media_Values] CHECK ([Bytes] BETWEEN 1 AND 10485760 AND (([Kind]='avatar' AND [VenueId] IS NULL) OR ([Kind] IN ('venue_photo','legal_document') AND [VenueId] IS NOT NULL))),
        CONSTRAINT [FK_MediaFiles_Users_OwnerId] FOREIGN KEY ([OwnerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_MediaFiles_Venues_VenueId] FOREIGN KEY ([VenueId]) REFERENCES [Venues] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124164432_MediaFiles'
)
BEGIN
    CREATE INDEX [IX_Venues_CoverFileId] ON [Venues] ([CoverFileId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124164432_MediaFiles'
)
BEGIN
    CREATE INDEX [IX_Users_AvatarFileId] ON [Users] ([AvatarFileId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124164432_MediaFiles'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_MediaFiles_OwnerId] ON [MediaFiles] ([OwnerId]) WHERE [Kind]=''avatar'' AND [DeletedAt] IS NULL');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124164432_MediaFiles'
)
BEGIN
    CREATE INDEX [IX_MediaFiles_VenueId_Kind_CreatedAt] ON [MediaFiles] ([VenueId], [Kind], [CreatedAt]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124164432_MediaFiles'
)
BEGIN
    ALTER TABLE [Users] ADD CONSTRAINT [FK_Users_MediaFiles_AvatarFileId] FOREIGN KEY ([AvatarFileId]) REFERENCES [MediaFiles] ([Id]) ON DELETE NO ACTION;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124164432_MediaFiles'
)
BEGIN
    ALTER TABLE [Venues] ADD CONSTRAINT [FK_Venues_MediaFiles_CoverFileId] FOREIGN KEY ([CoverFileId]) REFERENCES [MediaFiles] ([Id]) ON DELETE NO ACTION;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261124164432_MediaFiles'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261124164432_MediaFiles', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    ALTER TABLE [Users] DROP CONSTRAINT [CK_User_Role];
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    ALTER TABLE [Venues] ADD [AdminSuspended] bit NOT NULL DEFAULT CAST(0 AS bit);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    ALTER TABLE [Venues] ADD [DraftJson] nvarchar(4000) NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    ALTER TABLE [Venues] ADD [HasPublished] bit NOT NULL DEFAULT CAST(0 AS bit);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    ALTER TABLE [Venues] ADD [ReviewNote] nvarchar(1000) NOT NULL DEFAULT N'';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    ALTER TABLE [Venues] ADD [ReviewState] nvarchar(16) NOT NULL DEFAULT N'';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    UPDATE Venues SET HasPublished=1, ReviewState='approved';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    CREATE TABLE [AdminActions] (
        [Id] uniqueidentifier NOT NULL,
        [ActorId] uniqueidentifier NOT NULL,
        [Kind] nvarchar(20) NOT NULL,
        [Target] nvarchar(80) NOT NULL,
        [Active] bit NOT NULL,
        [Reason] nvarchar(1000) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_AdminActions] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_AdminActions_Users_ActorId] FOREIGN KEY ([ActorId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    CREATE TABLE [VenueSubmissions] (
        [Id] uniqueidentifier NOT NULL,
        [VenueId] nvarchar(80) NOT NULL,
        [SubmittedBy] uniqueidentifier NOT NULL,
        [SnapshotJson] nvarchar(max) NOT NULL,
        [Representative] nvarchar(100) NOT NULL,
        [Note] nvarchar(300) NOT NULL,
        [State] nvarchar(16) NOT NULL,
        [SubmittedAt] datetimeoffset NOT NULL,
        [ReviewedAt] datetimeoffset NULL,
        [ReviewedBy] uniqueidentifier NULL,
        [DecisionId] uniqueidentifier NULL,
        [ReviewNote] nvarchar(1000) NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_VenueSubmissions] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_Submission_State] CHECK ([State] IN ('pending','withdrawn','approved','supplement','rejected')),
        CONSTRAINT [FK_VenueSubmissions_Users_ReviewedBy] FOREIGN KEY ([ReviewedBy]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_VenueSubmissions_Users_SubmittedBy] FOREIGN KEY ([SubmittedBy]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_VenueSubmissions_Venues_VenueId] FOREIGN KEY ([VenueId]) REFERENCES [Venues] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    CREATE TABLE [SubmissionFiles] (
        [SubmissionId] uniqueidentifier NOT NULL,
        [FileId] uniqueidentifier NOT NULL,
        CONSTRAINT [PK_SubmissionFiles] PRIMARY KEY ([SubmissionId], [FileId]),
        CONSTRAINT [FK_SubmissionFiles_MediaFiles_FileId] FOREIGN KEY ([FileId]) REFERENCES [MediaFiles] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_SubmissionFiles_VenueSubmissions_SubmissionId] FOREIGN KEY ([SubmissionId]) REFERENCES [VenueSubmissions] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    EXEC(N'ALTER TABLE [Venues] ADD CONSTRAINT [CK_Venue_Review] CHECK ([ReviewState] IN (''draft'',''pending'',''approved'',''supplement'',''rejected''))');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    EXEC(N'ALTER TABLE [Users] ADD CONSTRAINT [CK_User_Role] CHECK ([Role] IN (''customer'',''owner'',''employee'',''admin''))');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    CREATE INDEX [IX_AdminActions_ActorId] ON [AdminActions] ([ActorId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    CREATE INDEX [IX_SubmissionFiles_FileId] ON [SubmissionFiles] ([FileId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    CREATE INDEX [IX_VenueSubmissions_ReviewedBy] ON [VenueSubmissions] ([ReviewedBy]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    CREATE INDEX [IX_VenueSubmissions_SubmittedBy] ON [VenueSubmissions] ([SubmittedBy]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_VenueSubmissions_VenueId] ON [VenueSubmissions] ([VenueId]) WHERE [State]=''pending''');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125001140_VenueReview'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261125001140_VenueReview', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125011851_StaffShiftWork'
)
BEGIN
    ALTER TABLE [StaffShifts] ADD [CheckInRequestId] uniqueidentifier NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125011851_StaffShiftWork'
)
BEGIN
    ALTER TABLE [StaffShifts] ADD [CheckOutRequestId] uniqueidentifier NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125011851_StaffShiftWork'
)
BEGIN
    ALTER TABLE [StaffShifts] ADD [CheckedInAt] datetimeoffset NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125011851_StaffShiftWork'
)
BEGIN
    ALTER TABLE [StaffShifts] ADD [CheckedOutAt] datetimeoffset NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125011851_StaffShiftWork'
)
BEGIN
    CREATE TABLE [ShiftChanges] (
        [Id] uniqueidentifier NOT NULL,
        [ShiftId] uniqueidentifier NOT NULL,
        [UserId] uniqueidentifier NOT NULL,
        [OriginalStart] datetimeoffset NOT NULL,
        [OriginalHours] int NOT NULL,
        [ShiftRevision] nvarchar(64) NOT NULL,
        [ProposedStart] datetimeoffset NOT NULL,
        [ProposedHours] int NOT NULL,
        [Reason] nvarchar(300) NOT NULL,
        [State] nvarchar(16) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [ReviewedAt] datetimeoffset NULL,
        [ReviewedBy] uniqueidentifier NULL,
        [DecisionId] uniqueidentifier NULL,
        [ReviewNote] nvarchar(300) NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_ShiftChanges] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_ShiftChange_Values] CHECK ([State] IN ('pending','approved','rejected','withdrawn') AND [OriginalHours] BETWEEN 1 AND 12 AND [ProposedHours] BETWEEN 1 AND 12),
        CONSTRAINT [FK_ShiftChanges_StaffProfiles_UserId] FOREIGN KEY ([UserId]) REFERENCES [StaffProfiles] ([UserId]) ON DELETE NO ACTION,
        CONSTRAINT [FK_ShiftChanges_StaffShifts_ShiftId] FOREIGN KEY ([ShiftId]) REFERENCES [StaffShifts] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_ShiftChanges_Users_ReviewedBy] FOREIGN KEY ([ReviewedBy]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125011851_StaffShiftWork'
)
BEGIN
    EXEC(N'ALTER TABLE [StaffShifts] ADD CONSTRAINT [CK_Shift_Clock] CHECK (([CheckedInAt] IS NULL AND [CheckInRequestId] IS NULL AND [CheckedOutAt] IS NULL AND [CheckOutRequestId] IS NULL) OR ([CheckedInAt] IS NOT NULL AND [CheckInRequestId] IS NOT NULL AND [Cancelled]=0 AND (([CheckedOutAt] IS NULL AND [CheckOutRequestId] IS NULL) OR ([CheckedOutAt]>=[CheckedInAt] AND [CheckOutRequestId] IS NOT NULL))))');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125011851_StaffShiftWork'
)
BEGIN
    CREATE INDEX [IX_ShiftChanges_ReviewedBy] ON [ShiftChanges] ([ReviewedBy]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125011851_StaffShiftWork'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_ShiftChanges_ShiftId] ON [ShiftChanges] ([ShiftId]) WHERE [State]=''pending''');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125011851_StaffShiftWork'
)
BEGIN
    CREATE INDEX [IX_ShiftChanges_UserId_CreatedAt] ON [ShiftChanges] ([UserId], [CreatedAt]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125011851_StaffShiftWork'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261125011851_StaffShiftWork', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE TABLE [SocialEvents] (
        [Id] uniqueidentifier NOT NULL,
        [VenueId] nvarchar(80) NOT NULL,
        [Title] nvarchar(150) NOT NULL,
        [Description] nvarchar(2000) NOT NULL,
        [Start] datetimeoffset NOT NULL,
        [Minutes] int NOT NULL,
        [Capacity] int NOT NULL,
        [Price] int NOT NULL,
        [Active] bit NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [CancelledAt] datetimeoffset NULL,
        [CancellationRequestId] uniqueidentifier NULL,
        [CancelReason] nvarchar(300) NOT NULL,
        [CreateHash] nvarchar(64) NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_SocialEvents] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_SocialEvent_Values] CHECK ([Minutes] BETWEEN 30 AND 240 AND [Minutes]%30=0 AND [Capacity] BETWEEN 2 AND 500 AND [Price] BETWEEN 10000 AND 1000000 AND [Price]%1000=0),
        CONSTRAINT [FK_SocialEvents_Venues_VenueId] FOREIGN KEY ([VenueId]) REFERENCES [Venues] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE TABLE [SocialCourts] (
        [EventId] uniqueidentifier NOT NULL,
        [CourtId] int NOT NULL,
        [BlockId] uniqueidentifier NULL,
        CONSTRAINT [PK_SocialCourts] PRIMARY KEY ([EventId], [CourtId]),
        CONSTRAINT [FK_SocialCourts_CourtBlocks_BlockId] FOREIGN KEY ([BlockId]) REFERENCES [CourtBlocks] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_SocialCourts_Courts_CourtId] FOREIGN KEY ([CourtId]) REFERENCES [Courts] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_SocialCourts_SocialEvents_EventId] FOREIGN KEY ([EventId]) REFERENCES [SocialEvents] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE TABLE [SocialActions] (
        [Id] uniqueidentifier NOT NULL,
        [OrderId] uniqueidentifier NOT NULL,
        [ActorId] uniqueidentifier NULL,
        [Kind] nvarchar(20) NOT NULL,
        [Hash] nvarchar(64) NOT NULL,
        [Note] nvarchar(300) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_SocialActions] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_SocialActions_Users_ActorId] FOREIGN KEY ([ActorId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE TABLE [SocialOrders] (
        [Id] uniqueidentifier NOT NULL,
        [EventId] uniqueidentifier NOT NULL,
        [CustomerId] uniqueidentifier NOT NULL,
        [Quantity] int NOT NULL,
        [UnitPrice] int NOT NULL,
        [Total] int NOT NULL,
        [EventTitle] nvarchar(150) NOT NULL,
        [VenueName] nvarchar(200) NOT NULL,
        [VenueAddress] nvarchar(400) NOT NULL,
        [Start] datetimeoffset NOT NULL,
        [Minutes] int NOT NULL,
        [ContactName] nvarchar(60) NOT NULL,
        [ContactPhone] nvarchar(10) NOT NULL,
        [Note] nvarchar(300) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [Deadline] datetimeoffset NOT NULL,
        [PaymentState] nvarchar(20) NOT NULL,
        [DraftProofId] uniqueidentifier NULL,
        [CurrentProofId] uniqueidentifier NULL,
        [PaidAt] datetimeoffset NULL,
        [PaidBy] uniqueidentifier NULL,
        [CheckedInAt] datetimeoffset NULL,
        [CheckedInBy] uniqueidentifier NULL,
        [CancellationState] nvarchar(16) NOT NULL,
        [CancelledAt] datetimeoffset NULL,
        [CancelReason] nvarchar(300) NOT NULL,
        [ReviewNote] nvarchar(300) NOT NULL,
        [RefundAmount] int NOT NULL,
        [RefundedAt] datetimeoffset NULL,
        [RefundedBy] uniqueidentifier NULL,
        [RefundMethod] nvarchar(16) NOT NULL,
        [RefundReference] nvarchar(100) NOT NULL,
        [QrSecret] nvarchar(64) NOT NULL,
        [CreateHash] nvarchar(64) NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_SocialOrders] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_SocialOrder_State] CHECK ([PaymentState] IN ('awaiting_proof','pending','rejected','paid') AND [CancellationState] IN ('none','requested','rejected','approved','expired') AND (([CancelledAt] IS NULL AND [CancellationState] NOT IN ('approved','expired')) OR ([CancelledAt] IS NOT NULL AND [CancellationState] IN ('approved','expired'))) AND (([PaidAt] IS NULL AND [PaidBy] IS NULL AND [PaymentState]<>'paid') OR ([PaidAt] IS NOT NULL AND [PaidBy] IS NOT NULL AND [PaymentState]='paid')) AND ([CheckedInAt] IS NULL OR ([PaidAt] IS NOT NULL AND [CancelledAt] IS NULL)) AND ([RefundedAt] IS NULL OR ([PaidAt] IS NOT NULL AND [CancelledAt] IS NOT NULL AND [RefundedBy] IS NOT NULL AND [RefundAmount]>0 AND [RefundMethod] IN ('cash','transfer')))),
        CONSTRAINT [CK_SocialOrder_Values] CHECK ([Quantity] BETWEEN 1 AND 2 AND [UnitPrice] BETWEEN 10000 AND 1000000 AND [Total]=CASE WHEN [Quantity]=2 THEN [UnitPrice]*18/10 ELSE [UnitPrice] END AND [RefundAmount] BETWEEN 0 AND [Total]),
        CONSTRAINT [FK_SocialOrders_SocialEvents_EventId] FOREIGN KEY ([EventId]) REFERENCES [SocialEvents] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_SocialOrders_Users_CheckedInBy] FOREIGN KEY ([CheckedInBy]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_SocialOrders_Users_CustomerId] FOREIGN KEY ([CustomerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_SocialOrders_Users_PaidBy] FOREIGN KEY ([PaidBy]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_SocialOrders_Users_RefundedBy] FOREIGN KEY ([RefundedBy]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE TABLE [SocialProofs] (
        [Id] uniqueidentifier NOT NULL,
        [OrderId] uniqueidentifier NOT NULL,
        [FileName] nvarchar(120) NOT NULL,
        [ContentType] nvarchar(40) NOT NULL,
        [Size] bigint NOT NULL,
        [Hash] nvarchar(64) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [SubmittedAt] datetimeoffset NULL,
        CONSTRAINT [PK_SocialProofs] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_SocialProof_Size] CHECK ([Size] BETWEEN 1 AND 400000),
        CONSTRAINT [FK_SocialProofs_SocialOrders_OrderId] FOREIGN KEY ([OrderId]) REFERENCES [SocialOrders] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE INDEX [IX_SocialActions_ActorId] ON [SocialActions] ([ActorId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE INDEX [IX_SocialActions_OrderId] ON [SocialActions] ([OrderId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE INDEX [IX_SocialCourts_BlockId] ON [SocialCourts] ([BlockId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE INDEX [IX_SocialCourts_CourtId] ON [SocialCourts] ([CourtId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE INDEX [IX_SocialEvents_VenueId_Start] ON [SocialEvents] ([VenueId], [Start]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE INDEX [IX_SocialOrders_CheckedInBy] ON [SocialOrders] ([CheckedInBy]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE INDEX [IX_SocialOrders_CurrentProofId] ON [SocialOrders] ([CurrentProofId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE INDEX [IX_SocialOrders_CustomerId_CreatedAt] ON [SocialOrders] ([CustomerId], [CreatedAt]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE INDEX [IX_SocialOrders_DraftProofId] ON [SocialOrders] ([DraftProofId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE INDEX [IX_SocialOrders_EventId_Deadline] ON [SocialOrders] ([EventId], [Deadline]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE INDEX [IX_SocialOrders_PaidBy] ON [SocialOrders] ([PaidBy]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE INDEX [IX_SocialOrders_RefundedBy] ON [SocialOrders] ([RefundedBy]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    CREATE INDEX [IX_SocialProofs_OrderId] ON [SocialProofs] ([OrderId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    ALTER TABLE [SocialActions] ADD CONSTRAINT [FK_SocialActions_SocialOrders_OrderId] FOREIGN KEY ([OrderId]) REFERENCES [SocialOrders] ([Id]) ON DELETE NO ACTION;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    ALTER TABLE [SocialOrders] ADD CONSTRAINT [FK_SocialOrders_SocialProofs_CurrentProofId] FOREIGN KEY ([CurrentProofId]) REFERENCES [SocialProofs] ([Id]) ON DELETE NO ACTION;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    ALTER TABLE [SocialOrders] ADD CONSTRAINT [FK_SocialOrders_SocialProofs_DraftProofId] FOREIGN KEY ([DraftProofId]) REFERENCES [SocialProofs] ([Id]) ON DELETE NO ACTION;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125132944_SocialTickets'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261125132944_SocialTickets', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE TABLE [TournamentEvents] (
        [Id] uniqueidentifier NOT NULL,
        [VenueId] nvarchar(80) NOT NULL,
        [Title] nvarchar(150) NOT NULL,
        [Description] nvarchar(2000) NOT NULL,
        [Start] datetimeoffset NOT NULL,
        [Minutes] int NOT NULL,
        [Capacity] int NOT NULL,
        [Price] int NOT NULL,
        [Active] bit NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [CancelledAt] datetimeoffset NULL,
        [CancellationRequestId] uniqueidentifier NULL,
        [CancelReason] nvarchar(300) NOT NULL,
        [CreateHash] nvarchar(64) NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_TournamentEvents] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_TournamentEvent_Values] CHECK ([Minutes] BETWEEN 30 AND 240 AND [Minutes]%30=0 AND [Capacity] BETWEEN 1 AND 32 AND [Price] BETWEEN 10000 AND 1000000 AND [Price]%1000=0),
        CONSTRAINT [FK_TournamentEvents_Venues_VenueId] FOREIGN KEY ([VenueId]) REFERENCES [Venues] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE TABLE [TournamentCourts] (
        [EventId] uniqueidentifier NOT NULL,
        [CourtId] int NOT NULL,
        [BlockId] uniqueidentifier NULL,
        CONSTRAINT [PK_TournamentCourts] PRIMARY KEY ([EventId], [CourtId]),
        CONSTRAINT [FK_TournamentCourts_CourtBlocks_BlockId] FOREIGN KEY ([BlockId]) REFERENCES [CourtBlocks] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_TournamentCourts_Courts_CourtId] FOREIGN KEY ([CourtId]) REFERENCES [Courts] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_TournamentCourts_TournamentEvents_EventId] FOREIGN KEY ([EventId]) REFERENCES [TournamentEvents] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE TABLE [TournamentActions] (
        [Id] uniqueidentifier NOT NULL,
        [OrderId] uniqueidentifier NOT NULL,
        [ActorId] uniqueidentifier NULL,
        [Kind] nvarchar(20) NOT NULL,
        [Hash] nvarchar(64) NOT NULL,
        [Note] nvarchar(300) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_TournamentActions] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_TournamentActions_Users_ActorId] FOREIGN KEY ([ActorId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE TABLE [TournamentMatchActions] (
        [Id] uniqueidentifier NOT NULL,
        [MatchId] uniqueidentifier NOT NULL,
        [ActorId] uniqueidentifier NOT NULL,
        [Kind] nvarchar(20) NOT NULL,
        [Hash] nvarchar(64) NOT NULL,
        [Note] nvarchar(300) NOT NULL,
        [BeforeJson] nvarchar(2000) NOT NULL,
        [AfterJson] nvarchar(2000) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_TournamentMatchActions] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_TournamentMatchActions_Users_ActorId] FOREIGN KEY ([ActorId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE TABLE [TournamentMatches] (
        [Id] uniqueidentifier NOT NULL,
        [EventId] uniqueidentifier NOT NULL,
        [First] uniqueidentifier NOT NULL,
        [Second] uniqueidentifier NOT NULL,
        [Start] datetimeoffset NOT NULL,
        [CourtId] int NOT NULL,
        [State] nvarchar(16) NOT NULL,
        [FirstScore] int NULL,
        [SecondScore] int NULL,
        [Note] nvarchar(300) NOT NULL,
        [CreateHash] nvarchar(64) NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_TournamentMatches] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_TournamentMatch_Values] CHECK ([First]<>[Second] AND [State] IN ('scheduled','completed','cancelled') AND (([State]='completed' AND [FirstScore] IS NOT NULL AND [SecondScore] IS NOT NULL AND [FirstScore] BETWEEN 0 AND 99 AND [SecondScore] BETWEEN 0 AND 99 AND [FirstScore]<>[SecondScore]) OR ([State]<>'completed' AND [FirstScore] IS NULL AND [SecondScore] IS NULL)) AND ([State]<>'cancelled' OR LEN([Note]) BETWEEN 5 AND 300)),
        CONSTRAINT [FK_TournamentMatches_Courts_CourtId] FOREIGN KEY ([CourtId]) REFERENCES [Courts] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_TournamentMatches_TournamentEvents_EventId] FOREIGN KEY ([EventId]) REFERENCES [TournamentEvents] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE TABLE [TournamentOrders] (
        [Id] uniqueidentifier NOT NULL,
        [EventId] uniqueidentifier NOT NULL,
        [CustomerId] uniqueidentifier NOT NULL,
        [TeamName] nvarchar(60) NOT NULL,
        [PartnerName] nvarchar(60) NOT NULL,
        [BirthYear] int NOT NULL,
        [Email] nvarchar(120) NOT NULL,
        [SkillLevel] nvarchar(3) NOT NULL,
        [AcceptedTerms] bit NOT NULL,
        [Quantity] int NOT NULL,
        [UnitPrice] int NOT NULL,
        [Total] int NOT NULL,
        [EventTitle] nvarchar(150) NOT NULL,
        [VenueName] nvarchar(200) NOT NULL,
        [VenueAddress] nvarchar(400) NOT NULL,
        [Start] datetimeoffset NOT NULL,
        [Minutes] int NOT NULL,
        [ContactName] nvarchar(60) NOT NULL,
        [ContactPhone] nvarchar(10) NOT NULL,
        [Note] nvarchar(300) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [Deadline] datetimeoffset NOT NULL,
        [PaymentState] nvarchar(20) NOT NULL,
        [DraftProofId] uniqueidentifier NULL,
        [CurrentProofId] uniqueidentifier NULL,
        [PaidAt] datetimeoffset NULL,
        [PaidBy] uniqueidentifier NULL,
        [CheckedInAt] datetimeoffset NULL,
        [CheckedInBy] uniqueidentifier NULL,
        [CancellationState] nvarchar(16) NOT NULL,
        [CancelledAt] datetimeoffset NULL,
        [CancelReason] nvarchar(300) NOT NULL,
        [ReviewNote] nvarchar(300) NOT NULL,
        [RefundAmount] int NOT NULL,
        [RefundedAt] datetimeoffset NULL,
        [RefundedBy] uniqueidentifier NULL,
        [RefundMethod] nvarchar(16) NOT NULL,
        [RefundReference] nvarchar(100) NOT NULL,
        [QrSecret] nvarchar(64) NOT NULL,
        [CreateHash] nvarchar(64) NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_TournamentOrders] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_TournamentOrder_State] CHECK ([PaymentState] IN ('awaiting_proof','pending','rejected','paid') AND [CancellationState] IN ('none','requested','rejected','approved','expired') AND (([CancelledAt] IS NULL AND [CancellationState] NOT IN ('approved','expired')) OR ([CancelledAt] IS NOT NULL AND [CancellationState] IN ('approved','expired'))) AND (([PaidAt] IS NULL AND [PaidBy] IS NULL AND [PaymentState]<>'paid') OR ([PaidAt] IS NOT NULL AND [PaidBy] IS NOT NULL AND [PaymentState]='paid')) AND ([CheckedInAt] IS NULL OR ([PaidAt] IS NOT NULL AND [CancelledAt] IS NULL)) AND ([RefundedAt] IS NULL OR ([PaidAt] IS NOT NULL AND [CancelledAt] IS NOT NULL AND [RefundedBy] IS NOT NULL AND [RefundAmount]>0 AND [RefundMethod] IN ('cash','transfer')))),
        CONSTRAINT [CK_TournamentOrder_Values] CHECK ([Quantity]=1 AND [UnitPrice] BETWEEN 10000 AND 1000000 AND [Total]=[UnitPrice] AND [BirthYear] BETWEEN 1900 AND 2100 AND [SkillLevel] IN ('3.0','3.5','4.0') AND [AcceptedTerms]=1 AND [RefundAmount] BETWEEN 0 AND [Total]),
        CONSTRAINT [FK_TournamentOrders_TournamentEvents_EventId] FOREIGN KEY ([EventId]) REFERENCES [TournamentEvents] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_TournamentOrders_Users_CheckedInBy] FOREIGN KEY ([CheckedInBy]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_TournamentOrders_Users_CustomerId] FOREIGN KEY ([CustomerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_TournamentOrders_Users_PaidBy] FOREIGN KEY ([PaidBy]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_TournamentOrders_Users_RefundedBy] FOREIGN KEY ([RefundedBy]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE TABLE [TournamentProofs] (
        [Id] uniqueidentifier NOT NULL,
        [OrderId] uniqueidentifier NOT NULL,
        [FileName] nvarchar(120) NOT NULL,
        [ContentType] nvarchar(40) NOT NULL,
        [Size] bigint NOT NULL,
        [Hash] nvarchar(64) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [SubmittedAt] datetimeoffset NULL,
        CONSTRAINT [PK_TournamentProofs] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_TournamentProof_Size] CHECK ([Size] BETWEEN 1 AND 400000),
        CONSTRAINT [FK_TournamentProofs_TournamentOrders_OrderId] FOREIGN KEY ([OrderId]) REFERENCES [TournamentOrders] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentActions_ActorId] ON [TournamentActions] ([ActorId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentActions_OrderId] ON [TournamentActions] ([OrderId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentCourts_BlockId] ON [TournamentCourts] ([BlockId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentCourts_CourtId] ON [TournamentCourts] ([CourtId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentEvents_VenueId_Start] ON [TournamentEvents] ([VenueId], [Start]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentMatchActions_ActorId] ON [TournamentMatchActions] ([ActorId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentMatchActions_MatchId] ON [TournamentMatchActions] ([MatchId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentMatches_CourtId_Start] ON [TournamentMatches] ([CourtId], [Start]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentMatches_EventId_Start] ON [TournamentMatches] ([EventId], [Start]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentMatches_First] ON [TournamentMatches] ([First]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentMatches_Second] ON [TournamentMatches] ([Second]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentOrders_CheckedInBy] ON [TournamentOrders] ([CheckedInBy]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentOrders_CurrentProofId] ON [TournamentOrders] ([CurrentProofId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentOrders_CustomerId_CreatedAt] ON [TournamentOrders] ([CustomerId], [CreatedAt]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentOrders_DraftProofId] ON [TournamentOrders] ([DraftProofId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_TournamentOrders_EventId_CustomerId] ON [TournamentOrders] ([EventId], [CustomerId]) WHERE [CancelledAt] IS NULL');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentOrders_EventId_Deadline] ON [TournamentOrders] ([EventId], [Deadline]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentOrders_PaidBy] ON [TournamentOrders] ([PaidBy]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentOrders_RefundedBy] ON [TournamentOrders] ([RefundedBy]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    CREATE INDEX [IX_TournamentProofs_OrderId] ON [TournamentProofs] ([OrderId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    ALTER TABLE [TournamentActions] ADD CONSTRAINT [FK_TournamentActions_TournamentOrders_OrderId] FOREIGN KEY ([OrderId]) REFERENCES [TournamentOrders] ([Id]) ON DELETE NO ACTION;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    ALTER TABLE [TournamentMatchActions] ADD CONSTRAINT [FK_TournamentMatchActions_TournamentMatches_MatchId] FOREIGN KEY ([MatchId]) REFERENCES [TournamentMatches] ([Id]) ON DELETE NO ACTION;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    ALTER TABLE [TournamentMatches] ADD CONSTRAINT [FK_TournamentMatches_TournamentOrders_First] FOREIGN KEY ([First]) REFERENCES [TournamentOrders] ([Id]) ON DELETE NO ACTION;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    ALTER TABLE [TournamentMatches] ADD CONSTRAINT [FK_TournamentMatches_TournamentOrders_Second] FOREIGN KEY ([Second]) REFERENCES [TournamentOrders] ([Id]) ON DELETE NO ACTION;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    ALTER TABLE [TournamentOrders] ADD CONSTRAINT [FK_TournamentOrders_TournamentProofs_CurrentProofId] FOREIGN KEY ([CurrentProofId]) REFERENCES [TournamentProofs] ([Id]) ON DELETE NO ACTION;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    ALTER TABLE [TournamentOrders] ADD CONSTRAINT [FK_TournamentOrders_TournamentProofs_DraftProofId] FOREIGN KEY ([DraftProofId]) REFERENCES [TournamentProofs] ([Id]) ON DELETE NO ACTION;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261125142528_TournamentRegistrations'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261125142528_TournamentRegistrations', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE TABLE [CommunityGroup] (
        [Id] nvarchar(80) NOT NULL,
        [OwnerId] uniqueidentifier NOT NULL,
        [Name] nvarchar(80) NOT NULL,
        [Description] nvarchar(1000) NOT NULL,
        [Capacity] int NOT NULL,
        [State] nvarchar(16) NOT NULL,
        [Reason] nvarchar(300) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [UpdatedAt] datetimeoffset NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_CommunityGroup] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_CommunityGroup_Values] CHECK ([Capacity] BETWEEN 2 AND 500 AND LEN([Name]) BETWEEN 1 AND 80 AND LEN([Description]) BETWEEN 10 AND 1000 AND [State] IN ('pending','approved','suspended','rejected')),
        CONSTRAINT [FK_CommunityGroup_Users_OwnerId] FOREIGN KEY ([OwnerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE TABLE [EngagementAction] (
        [Id] uniqueidentifier NOT NULL,
        [ActorId] uniqueidentifier NOT NULL,
        [Operation] nvarchar(80) NOT NULL,
        [Target] nvarchar(80) NOT NULL,
        [Hash] nvarchar(64) NOT NULL,
        [RequestJson] nvarchar(max) NOT NULL,
        [ResponseJson] nvarchar(max) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_EngagementAction] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_EngagementAction_Users_ActorId] FOREIGN KEY ([ActorId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE TABLE [EngagementReview] (
        [Id] uniqueidentifier NOT NULL,
        [UpdatedAt] datetimeoffset NOT NULL,
        [BookingId] uniqueidentifier NOT NULL,
        [AuthorId] uniqueidentifier NOT NULL,
        [VenueId] nvarchar(80) NOT NULL,
        [Stars] int NOT NULL,
        [Message] nvarchar(1000) NOT NULL,
        [Hidden] bit NOT NULL,
        [Reason] nvarchar(300) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_EngagementReview] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_EngagementReview_Values] CHECK ([Stars] BETWEEN 1 AND 5 AND LEN([Message]) BETWEEN 10 AND 1000 AND ([Hidden]=0 OR LEN([Reason]) BETWEEN 5 AND 300)),
        CONSTRAINT [FK_EngagementReview_Bookings_BookingId] FOREIGN KEY ([BookingId]) REFERENCES [Bookings] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_EngagementReview_Users_AuthorId] FOREIGN KEY ([AuthorId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_EngagementReview_Venues_VenueId] FOREIGN KEY ([VenueId]) REFERENCES [Venues] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE TABLE [SupportTicket] (
        [Id] uniqueidentifier NOT NULL,
        [CreatorId] uniqueidentifier NOT NULL,
        [Subject] nvarchar(80) NOT NULL,
        [Message] nvarchar(1000) NOT NULL,
        [ReferenceKind] nvarchar(16) NOT NULL,
        [ReferenceId] uniqueidentifier NULL,
        [Closed] bit NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [UpdatedAt] datetimeoffset NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_SupportTicket] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_SupportTicket_Values] CHECK (LEN([Subject]) BETWEEN 1 AND 80 AND LEN([Message]) BETWEEN 10 AND 1000 AND (([ReferenceKind]='none' AND [ReferenceId] IS NULL) OR ([ReferenceKind] IN ('booking','social','tournament') AND [ReferenceId] IS NOT NULL AND [ReferenceId]<>'00000000-0000-0000-0000-000000000000'))),
        CONSTRAINT [FK_SupportTicket_Users_CreatorId] FOREIGN KEY ([CreatorId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE TABLE [CommunityMember] (
        [GroupId] nvarchar(80) NOT NULL,
        [UserId] uniqueidentifier NOT NULL,
        [JoinedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_CommunityMember] PRIMARY KEY ([GroupId], [UserId]),
        CONSTRAINT [FK_CommunityMember_CommunityGroup_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [CommunityGroup] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_CommunityMember_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE TABLE [CommunityPost] (
        [Id] uniqueidentifier NOT NULL,
        [AuthorId] uniqueidentifier NOT NULL,
        [GroupId] nvarchar(80) NOT NULL,
        [Message] nvarchar(1000) NOT NULL,
        [Hidden] bit NOT NULL,
        [Deleted] bit NOT NULL,
        [Reason] nvarchar(300) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [UpdatedAt] datetimeoffset NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_CommunityPost] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_CommunityPost_Message] CHECK (LEN([Message]) BETWEEN 10 AND 1000 AND ([Hidden]=0 OR LEN([Reason]) BETWEEN 5 AND 300)),
        CONSTRAINT [FK_CommunityPost_CommunityGroup_GroupId] FOREIGN KEY ([GroupId]) REFERENCES [CommunityGroup] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_CommunityPost_Users_AuthorId] FOREIGN KEY ([AuthorId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE TABLE [SupportMessage] (
        [Id] uniqueidentifier NOT NULL,
        [TicketId] uniqueidentifier NOT NULL,
        [AuthorId] uniqueidentifier NOT NULL,
        [Message] nvarchar(2000) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_SupportMessage] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_SupportMessage_Length] CHECK (LEN([Message]) BETWEEN 1 AND 2000),
        CONSTRAINT [FK_SupportMessage_SupportTicket_TicketId] FOREIGN KEY ([TicketId]) REFERENCES [SupportTicket] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_SupportMessage_Users_AuthorId] FOREIGN KEY ([AuthorId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE INDEX [IX_CommunityGroup_OwnerId] ON [CommunityGroup] ([OwnerId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE INDEX [IX_CommunityGroup_State_CreatedAt_Id] ON [CommunityGroup] ([State], [CreatedAt], [Id]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE INDEX [IX_CommunityMember_UserId_GroupId] ON [CommunityMember] ([UserId], [GroupId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE INDEX [IX_CommunityPost_AuthorId_CreatedAt_Id] ON [CommunityPost] ([AuthorId], [CreatedAt], [Id]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE INDEX [IX_CommunityPost_GroupId_Hidden_Deleted_CreatedAt_Id] ON [CommunityPost] ([GroupId], [Hidden], [Deleted], [CreatedAt], [Id]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE INDEX [IX_EngagementAction_ActorId_CreatedAt_Id] ON [EngagementAction] ([ActorId], [CreatedAt], [Id]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE INDEX [IX_EngagementReview_AuthorId_CreatedAt_Id] ON [EngagementReview] ([AuthorId], [CreatedAt], [Id]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE UNIQUE INDEX [IX_EngagementReview_BookingId] ON [EngagementReview] ([BookingId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE INDEX [IX_EngagementReview_VenueId_Hidden_CreatedAt_Id] ON [EngagementReview] ([VenueId], [Hidden], [CreatedAt], [Id]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE INDEX [IX_SupportMessage_AuthorId] ON [SupportMessage] ([AuthorId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE INDEX [IX_SupportMessage_TicketId_CreatedAt_Id] ON [SupportMessage] ([TicketId], [CreatedAt], [Id]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE INDEX [IX_SupportTicket_Closed_CreatedAt_Id] ON [SupportTicket] ([Closed], [CreatedAt], [Id]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    CREATE INDEX [IX_SupportTicket_CreatorId_Closed_CreatedAt_Id] ON [SupportTicket] ([CreatorId], [Closed], [CreatedAt], [Id]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071117_CommunityEngagement'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261126071117_CommunityEngagement', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071327_CommunityMembershipApproval'
)
BEGIN
    ALTER TABLE [CommunityMember] ADD [Id] uniqueidentifier NOT NULL DEFAULT (NEWID());
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071327_CommunityMembershipApproval'
)
BEGIN
    ALTER TABLE [CommunityMember] ADD [Revision] rowversion NOT NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071327_CommunityMembershipApproval'
)
BEGIN
    ALTER TABLE [CommunityMember] ADD [State] nvarchar(16) NOT NULL DEFAULT N'approved';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071327_CommunityMembershipApproval'
)
BEGIN
    ALTER TABLE [CommunityGroup] ADD [RequiresApproval] bit NOT NULL DEFAULT CAST(0 AS bit);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071327_CommunityMembershipApproval'
)
BEGIN
    CREATE UNIQUE INDEX [IX_CommunityMember_Id] ON [CommunityMember] ([Id]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071327_CommunityMembershipApproval'
)
BEGIN
    EXEC(N'ALTER TABLE [CommunityMember] ADD CONSTRAINT [CK_CommunityMember_State] CHECK ([State] IN (''pending'',''approved''))');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071327_CommunityMembershipApproval'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261126071327_CommunityMembershipApproval', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071419_SupportStateNote'
)
BEGIN
    ALTER TABLE [SupportTicket] ADD [StateNote] nvarchar(300) NOT NULL DEFAULT N'';
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126071419_SupportStateNote'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261126071419_SupportStateNote', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE TABLE [CommunicationAction] (
        [Id] uniqueidentifier NOT NULL,
        [ActorId] uniqueidentifier NOT NULL,
        [Operation] nvarchar(200) NOT NULL,
        [Hash] nvarchar(64) NOT NULL,
        [Response] nvarchar(max) NOT NULL,
        CONSTRAINT [PK_CommunicationAction] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_CommunicationAction_Users_ActorId] FOREIGN KEY ([ActorId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE TABLE [CommunicationPreference] (
        [UserId] uniqueidentifier NOT NULL,
        [ReminderEnabled] bit NOT NULL,
        [ReminderMinutes] int NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_CommunicationPreference] PRIMARY KEY ([UserId]),
        CONSTRAINT [CK_ReminderMinutes] CHECK ([ReminderMinutes] IN (1,15,30,60)),
        CONSTRAINT [FK_CommunicationPreference_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE TABLE [DirectConversation] (
        [Id] uniqueidentifier NOT NULL,
        [UserA] uniqueidentifier NOT NULL,
        [UserB] uniqueidentifier NOT NULL,
        [UpdatedAt] datetimeoffset NOT NULL,
        [ReadA] bigint NOT NULL,
        [ReadB] bigint NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_DirectConversation] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_DirectPair] CHECK ([UserA]<>[UserB]),
        CONSTRAINT [FK_DirectConversation_Users_UserA] FOREIGN KEY ([UserA]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_DirectConversation_Users_UserB] FOREIGN KEY ([UserB]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE TABLE [UserNotice] (
        [Id] uniqueidentifier NOT NULL,
        [Sequence] bigint NOT NULL IDENTITY,
        [RecipientId] uniqueidentifier NOT NULL,
        [EventKey] nvarchar(180) NOT NULL,
        [ReferenceKind] nvarchar(40) NOT NULL,
        [Kind] nvarchar(60) NOT NULL,
        [ReferenceId] nvarchar(80) NOT NULL,
        [Title] nvarchar(150) NOT NULL,
        [Message] nvarchar(2000) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [ReadAt] datetimeoffset NULL,
        [DeletedAt] datetimeoffset NULL,
        CONSTRAINT [PK_UserNotice] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_UserNotice_Users_RecipientId] FOREIGN KEY ([RecipientId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE TABLE [VenueFavorite] (
        [UserId] uniqueidentifier NOT NULL,
        [VenueId] nvarchar(80) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_VenueFavorite] PRIMARY KEY ([UserId], [VenueId]),
        CONSTRAINT [FK_VenueFavorite_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE TABLE [ChatFile] (
        [Id] uniqueidentifier NOT NULL,
        [OwnerId] uniqueidentifier NOT NULL,
        [ConversationId] uniqueidentifier NOT NULL,
        [FileName] nvarchar(120) NOT NULL,
        [Kind] nvarchar(10) NOT NULL,
        [Hash] nvarchar(64) NOT NULL,
        [ContentType] nvarchar(32) NOT NULL,
        [Bytes] int NOT NULL,
        [DurationMillis] int NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_ChatFile] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_ChatFile] CHECK (([Kind]='image' AND [Bytes] BETWEEN 1 AND 400000 AND [DurationMillis] IS NULL AND [ContentType] IN ('image/png','image/jpeg')) OR ([Kind]='voice' AND [Bytes] BETWEEN 44 AND 700000 AND [DurationMillis] BETWEEN 500 AND 21000 AND [ContentType]='audio/wav')),
        CONSTRAINT [FK_ChatFile_DirectConversation_ConversationId] FOREIGN KEY ([ConversationId]) REFERENCES [DirectConversation] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_ChatFile_Users_OwnerId] FOREIGN KEY ([OwnerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE TABLE [DirectMessage] (
        [Id] uniqueidentifier NOT NULL,
        [Sequence] bigint NOT NULL IDENTITY,
        [ConversationId] uniqueidentifier NOT NULL,
        [SenderId] uniqueidentifier NOT NULL,
        [ReceiverId] uniqueidentifier NOT NULL,
        [Text] nvarchar(2000) NOT NULL,
        [FileId] uniqueidentifier NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [ReadAt] datetimeoffset NULL,
        CONSTRAINT [PK_DirectMessage] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_DirectMessage] CHECK ([SenderId]<>[ReceiverId] AND (LEN([Text]) BETWEEN 1 AND 2000 OR [FileId] IS NOT NULL)),
        CONSTRAINT [FK_DirectMessage_ChatFile_FileId] FOREIGN KEY ([FileId]) REFERENCES [ChatFile] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_DirectMessage_DirectConversation_ConversationId] FOREIGN KEY ([ConversationId]) REFERENCES [DirectConversation] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_DirectMessage_Users_ReceiverId] FOREIGN KEY ([ReceiverId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_DirectMessage_Users_SenderId] FOREIGN KEY ([SenderId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE INDEX [IX_ChatFile_ConversationId] ON [ChatFile] ([ConversationId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE INDEX [IX_ChatFile_OwnerId_Kind] ON [ChatFile] ([OwnerId], [Kind]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE INDEX [IX_CommunicationAction_ActorId] ON [CommunicationAction] ([ActorId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE UNIQUE INDEX [IX_DirectConversation_UserA_UserB] ON [DirectConversation] ([UserA], [UserB]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE INDEX [IX_DirectConversation_UserB] ON [DirectConversation] ([UserB]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE INDEX [IX_DirectMessage_ConversationId_Sequence] ON [DirectMessage] ([ConversationId], [Sequence]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_DirectMessage_FileId] ON [DirectMessage] ([FileId]) WHERE [FileId] IS NOT NULL');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE INDEX [IX_DirectMessage_ReceiverId_ReadAt] ON [DirectMessage] ([ReceiverId], [ReadAt]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE INDEX [IX_DirectMessage_SenderId] ON [DirectMessage] ([SenderId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE UNIQUE INDEX [IX_DirectMessage_Sequence] ON [DirectMessage] ([Sequence]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE INDEX [IX_UserNotice_RecipientId_DeletedAt_Id] ON [UserNotice] ([RecipientId], [DeletedAt], [Id]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE UNIQUE INDEX [IX_UserNotice_RecipientId_EventKey] ON [UserNotice] ([RecipientId], [EventKey]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    CREATE UNIQUE INDEX [IX_UserNotice_Sequence] ON [UserNotice] ([Sequence]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126124216_CommunicationStep8'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261126124216_CommunicationStep8', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126133256_ReportsRealtimeStep9'
)
BEGIN
    CREATE TABLE [LiveChange] (
        [Id] bigint NOT NULL IDENTITY,
        [UserId] uniqueidentifier NULL,
        [Scope] nvarchar(24) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [DispatchedAt] datetimeoffset NULL,
        CONSTRAINT [PK_LiveChange] PRIMARY KEY ([Id])
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126133256_ReportsRealtimeStep9'
)
BEGIN
    CREATE INDEX [IX_LiveChange_DispatchedAt_Id] ON [LiveChange] ([DispatchedAt], [Id]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126133256_ReportsRealtimeStep9'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261126133256_ReportsRealtimeStep9', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126153520_PushNotificationsStep10'
)
BEGIN
    CREATE TABLE [PushAction] (
        [Id] uniqueidentifier NOT NULL,
        [ActorId] uniqueidentifier NOT NULL,
        [Hash] nvarchar(64) NOT NULL,
        [Operation] nvarchar(40) NOT NULL,
        [Response] nvarchar(max) NOT NULL,
        CONSTRAINT [PK_PushAction] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_PushAction_Users_ActorId] FOREIGN KEY ([ActorId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126153520_PushNotificationsStep10'
)
BEGIN
    CREATE TABLE [PushDevice] (
        [Id] uniqueidentifier NOT NULL,
        [UserId] uniqueidentifier NOT NULL,
        [BindingId] uniqueidentifier NOT NULL,
        [SecretHash] nvarchar(64) NOT NULL,
        [TokenHash] nvarchar(64) NULL,
        [TokenCipher] nvarchar(max) NOT NULL,
        [SecurityVersion] int NOT NULL,
        [Active] bit NOT NULL,
        [UpdatedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_PushDevice] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_PushDevice_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126153520_PushNotificationsStep10'
)
BEGIN
    CREATE TABLE [PushPreference] (
        [UserId] uniqueidentifier NOT NULL,
        [Enabled] bit NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_PushPreference] PRIMARY KEY ([UserId]),
        CONSTRAINT [FK_PushPreference_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126153520_PushNotificationsStep10'
)
BEGIN
    CREATE TABLE [PushDelivery] (
        [Id] uniqueidentifier NOT NULL,
        [NoticeId] uniqueidentifier NOT NULL,
        [DeviceId] uniqueidentifier NOT NULL,
        [UserId] uniqueidentifier NOT NULL,
        [BindingId] uniqueidentifier NOT NULL,
        [State] nvarchar(16) NOT NULL,
        [Attempts] int NOT NULL,
        [ExpiresAt] datetimeoffset NOT NULL,
        [NextAttempt] datetimeoffset NOT NULL,
        [LeaseId] uniqueidentifier NULL,
        [LeaseUntil] datetimeoffset NULL,
        [SentAt] datetimeoffset NULL,
        [ErrorCode] nvarchar(40) NOT NULL,
        CONSTRAINT [PK_PushDelivery] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_PushDelivery_PushDevice_DeviceId] FOREIGN KEY ([DeviceId]) REFERENCES [PushDevice] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_PushDelivery_UserNotice_NoticeId] FOREIGN KEY ([NoticeId]) REFERENCES [UserNotice] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126153520_PushNotificationsStep10'
)
BEGIN
    CREATE INDEX [IX_PushAction_ActorId] ON [PushAction] ([ActorId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126153520_PushNotificationsStep10'
)
BEGIN
    CREATE INDEX [IX_PushDelivery_DeviceId] ON [PushDelivery] ([DeviceId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126153520_PushNotificationsStep10'
)
BEGIN
    CREATE UNIQUE INDEX [IX_PushDelivery_NoticeId_DeviceId_BindingId] ON [PushDelivery] ([NoticeId], [DeviceId], [BindingId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126153520_PushNotificationsStep10'
)
BEGIN
    CREATE INDEX [IX_PushDelivery_State_NextAttempt_LeaseUntil] ON [PushDelivery] ([State], [NextAttempt], [LeaseUntil]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126153520_PushNotificationsStep10'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_PushDevice_TokenHash] ON [PushDevice] ([TokenHash]) WHERE [TokenHash] IS NOT NULL');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126153520_PushNotificationsStep10'
)
BEGIN
    CREATE INDEX [IX_PushDevice_UserId_Active] ON [PushDevice] ([UserId], [Active]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126153520_PushNotificationsStep10'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261126153520_PushNotificationsStep10', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126175931_FirebaseIdentityBridge'
)
BEGIN
    CREATE TABLE [FirebaseIdentity] (
        [ProjectId] nvarchar(64) COLLATE Latin1_General_100_BIN2 NOT NULL,
        [Uid] nvarchar(128) COLLATE Latin1_General_100_BIN2 NOT NULL,
        [UserId] uniqueidentifier NOT NULL,
        [Provider] nvarchar(32) NOT NULL,
        [LinkedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_FirebaseIdentity] PRIMARY KEY ([ProjectId], [Uid]),
        CONSTRAINT [FK_FirebaseIdentity_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126175931_FirebaseIdentityBridge'
)
BEGIN
    CREATE UNIQUE INDEX [IX_FirebaseIdentity_UserId_ProjectId] ON [FirebaseIdentity] ([UserId], [ProjectId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126175931_FirebaseIdentityBridge'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261126175931_FirebaseIdentityBridge', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126231002_FirebaseAccountLinkStep5'
)
BEGIN
    ALTER TABLE [FirebaseIdentity] ADD [VerifiedEmail] nvarchar(160) NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126231002_FirebaseAccountLinkStep5'
)
BEGIN
    CREATE TABLE [FirebaseLinkAction] (
        [Id] uniqueidentifier NOT NULL,
        [UserId] uniqueidentifier NOT NULL,
        [Hash] nvarchar(64) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_FirebaseLinkAction] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_FirebaseLinkAction_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126231002_FirebaseAccountLinkStep5'
)
BEGIN
    EXEC(N'CREATE UNIQUE INDEX [IX_FirebaseIdentity_ProjectId_VerifiedEmail] ON [FirebaseIdentity] ([ProjectId], [VerifiedEmail]) WHERE [VerifiedEmail] IS NOT NULL');
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126231002_FirebaseAccountLinkStep5'
)
BEGIN
    CREATE INDEX [IX_FirebaseLinkAction_UserId_CreatedAt] ON [FirebaseLinkAction] ([UserId], [CreatedAt]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261126231002_FirebaseAccountLinkStep5'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261126231002_FirebaseAccountLinkStep5', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127045107_FirebasePasswordMigrationStep7'
)
BEGIN
    ALTER TABLE [FirebaseIdentity] ADD [PasswordEnabled] bit NOT NULL DEFAULT CAST(0 AS bit);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127045107_FirebasePasswordMigrationStep7'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261127045107_FirebasePasswordMigrationStep7', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127045403_BackfillFirebasePasswordProviders'
)
BEGIN
    UPDATE [FirebaseIdentity] SET [PasswordEnabled]=1 WHERE [Provider]='password'
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127045403_BackfillFirebasePasswordProviders'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261127045403_BackfillFirebasePasswordProviders', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127050918_DeviceSessionLifecycleStep8'
)
BEGIN
    ALTER TABLE [PushDevice] ADD [SessionId] uniqueidentifier NULL;
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127050918_DeviceSessionLifecycleStep8'
)
BEGIN
    CREATE TABLE [ApiSession] (
        [Id] uniqueidentifier NOT NULL,
        [UserId] uniqueidentifier NOT NULL,
        [Version] int NOT NULL,
        [Role] nvarchar(20) NOT NULL,
        [SecretHash] nvarchar(64) NOT NULL,
        [ProjectId] nvarchar(64) NULL,
        [Uid] nvarchar(128) COLLATE Latin1_General_100_BIN2 NULL,
        [AuthTime] bigint NOT NULL,
        [Revoked] bit NOT NULL,
        [Expires] datetimeoffset NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_ApiSession] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_ApiSession_Users_UserId] FOREIGN KEY ([UserId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127050918_DeviceSessionLifecycleStep8'
)
BEGIN
    CREATE INDEX [IX_ApiSession_UserId_Revoked] ON [ApiSession] ([UserId], [Revoked]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127050918_DeviceSessionLifecycleStep8'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261127050918_DeviceSessionLifecycleStep8', N'10.0.13');
END;

COMMIT;
GO

BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127053346_RebindPushDeviceSessions'
)
BEGIN
    UPDATE [PushDevice] SET [Active]=0,[TokenHash]=NULL,[TokenCipher]='' WHERE [SessionId] IS NULL
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127053346_RebindPushDeviceSessions'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261127053346_RebindPushDeviceSessions', N'10.0.13');
END;

COMMIT;
GO

