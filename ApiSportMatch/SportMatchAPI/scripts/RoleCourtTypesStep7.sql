-- Apply only after explicit approval and a verified COPY_ONLY/CHECKSUM backup.
SET XACT_ABORT ON;
IF DB_NAME() <> N'SportMatchDb' THROW 51240, 'Wrong database: expected SportMatchDb.', 1;
IF NOT EXISTS(SELECT 1 FROM dbo.__EFMigrationsHistory WHERE MigrationId=N'20261127211622_BookingVouchers')
 THROW 51241, 'BookingVouchers migration is required.', 1;
GO
BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127215728_RoleCourtTypesStep7'
)
BEGIN
    CREATE TABLE [ManagedCourtType] (
        [Id] uniqueidentifier NOT NULL,
        [OwnerId] uniqueidentifier NOT NULL,
        [Name] nvarchar(80) NOT NULL,
        [NormalizedName] nvarchar(80) NOT NULL,
        [Sport] nvarchar(40) NOT NULL,
        [Description] nvarchar(1000) NOT NULL,
        [State] nvarchar(16) NOT NULL,
        [Reason] nvarchar(300) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        [UpdatedAt] datetimeoffset NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_ManagedCourtType] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_ManagedCourtType_State] CHECK ([State] IN ('draft','pending','approved','rejected','supplement','suspended') AND LEN([Name]) BETWEEN 3 AND 80 AND LEN([Description]) BETWEEN 5 AND 1000),
        CONSTRAINT [FK_ManagedCourtType_Users_OwnerId] FOREIGN KEY ([OwnerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127215728_RoleCourtTypesStep7'
)
BEGIN
    CREATE INDEX [IX_ManagedCourtType_OwnerId_State_UpdatedAt] ON [ManagedCourtType] ([OwnerId], [State], [UpdatedAt]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127215728_RoleCourtTypesStep7'
)
BEGIN
    CREATE UNIQUE INDEX [IX_ManagedCourtType_Sport_NormalizedName] ON [ManagedCourtType] ([Sport], [NormalizedName]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127215728_RoleCourtTypesStep7'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261127215728_RoleCourtTypesStep7', N'10.0.13');
END;

COMMIT;
GO

