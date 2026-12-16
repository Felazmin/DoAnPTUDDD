-- Review/apply only after a verified backup and explicit approval.
IF DB_NAME() <> N'SportMatchDb'
    THROW 51220, 'Wrong database: expected SportMatchDb.', 1;
IF NOT EXISTS (SELECT 1 FROM dbo.__EFMigrationsHistory WHERE MigrationId=N'20261127201512_BookingTransferPayments')
    THROW 51221, 'BookingTransferPayments migration is required.', 1;
GO
BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127211622_BookingVouchers'
)
BEGIN
    CREATE TABLE [BookingVoucherCampaign] (
        [Id] uniqueidentifier NOT NULL,
        [IssuerId] uniqueidentifier NOT NULL,
        [OwnerId] uniqueidentifier NULL,
        [Code] nvarchar(30) NOT NULL,
        [Title] nvarchar(120) NOT NULL,
        [VenueId] nvarchar(80) NULL,
        [Sport] nvarchar(40) NOT NULL,
        [Kind] nvarchar(10) NOT NULL,
        [Value] int NOT NULL,
        [MaxDiscount] int NOT NULL,
        [Minimum] int NOT NULL,
        [FromDate] date NOT NULL,
        [ToDate] date NOT NULL,
        [TotalLimit] int NOT NULL,
        [PerCustomerLimit] int NOT NULL,
        [Active] bit NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [UpdatedAt] datetimeoffset NOT NULL,
        [UpdatedBy] uniqueidentifier NOT NULL,
        [CreateHash] nvarchar(64) NOT NULL,
        [LastRequestId] uniqueidentifier NOT NULL,
        [LastRequestHash] nvarchar(64) NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_BookingVoucherCampaign] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_Voucher_Rules] CHECK ([TotalLimit]>0 AND [PerCustomerLimit]>0 AND [PerCustomerLimit]<=[TotalLimit] AND [Minimum]>=0 AND [ToDate]>=[FromDate] AND (([Kind]='percent' AND [Value] BETWEEN 1 AND 90 AND [MaxDiscount]>0) OR ([Kind]='amount' AND [Value]>0 AND [Minimum]>=[Value]+1000))),
        CONSTRAINT [FK_BookingVoucherCampaign_Users_IssuerId] FOREIGN KEY ([IssuerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_BookingVoucherCampaign_Users_OwnerId] FOREIGN KEY ([OwnerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_BookingVoucherCampaign_Venues_VenueId] FOREIGN KEY ([VenueId]) REFERENCES [Venues] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127211622_BookingVouchers'
)
BEGIN
    CREATE TABLE [BookingVoucherUse] (
        [BookingId] uniqueidentifier NOT NULL,
        [CampaignId] uniqueidentifier NOT NULL,
        [CustomerId] uniqueidentifier NOT NULL,
        [Code] nvarchar(30) NOT NULL,
        [Title] nvarchar(120) NOT NULL,
        [CampaignRevision] nvarchar(64) NOT NULL,
        [Subtotal] int NOT NULL,
        [Discount] int NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [ReleasedAt] datetimeoffset NULL,
        CONSTRAINT [PK_BookingVoucherUse] PRIMARY KEY ([BookingId]),
        CONSTRAINT [CK_VoucherUse_Money] CHECK ([Discount]>0 AND [Subtotal]>[Discount]),
        CONSTRAINT [FK_BookingVoucherUse_BookingVoucherCampaign_CampaignId] FOREIGN KEY ([CampaignId]) REFERENCES [BookingVoucherCampaign] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_BookingVoucherUse_Bookings_BookingId] FOREIGN KEY ([BookingId]) REFERENCES [Bookings] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_BookingVoucherUse_Users_CustomerId] FOREIGN KEY ([CustomerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127211622_BookingVouchers'
)
BEGIN
    CREATE UNIQUE INDEX [IX_BookingVoucherCampaign_Code] ON [BookingVoucherCampaign] ([Code]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127211622_BookingVouchers'
)
BEGIN
    CREATE INDEX [IX_BookingVoucherCampaign_IssuerId] ON [BookingVoucherCampaign] ([IssuerId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127211622_BookingVouchers'
)
BEGIN
    CREATE INDEX [IX_BookingVoucherCampaign_OwnerId] ON [BookingVoucherCampaign] ([OwnerId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127211622_BookingVouchers'
)
BEGIN
    CREATE INDEX [IX_BookingVoucherCampaign_VenueId] ON [BookingVoucherCampaign] ([VenueId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127211622_BookingVouchers'
)
BEGIN
    CREATE INDEX [IX_BookingVoucherUse_CampaignId_CustomerId_ReleasedAt] ON [BookingVoucherUse] ([CampaignId], [CustomerId], [ReleasedAt]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127211622_BookingVouchers'
)
BEGIN
    CREATE INDEX [IX_BookingVoucherUse_CustomerId] ON [BookingVoucherUse] ([CustomerId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127211622_BookingVouchers'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261127211622_BookingVouchers', N'10.0.13');
END;

COMMIT;
GO

