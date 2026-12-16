BEGIN TRANSACTION;
IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127201512_BookingTransferPayments'
)
BEGIN
    CREATE TABLE [BookingPaymentAction] (
        [Id] uniqueidentifier NOT NULL,
        [BookingId] uniqueidentifier NOT NULL,
        [ActorId] uniqueidentifier NOT NULL,
        [Approve] bit NOT NULL,
        [Note] nvarchar(300) NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_BookingPaymentAction] PRIMARY KEY ([Id]),
        CONSTRAINT [FK_BookingPaymentAction_Bookings_BookingId] FOREIGN KEY ([BookingId]) REFERENCES [Bookings] ([Id]) ON DELETE NO ACTION,
        CONSTRAINT [FK_BookingPaymentAction_Users_ActorId] FOREIGN KEY ([ActorId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127201512_BookingTransferPayments'
)
BEGIN
    CREATE TABLE [BookingProof] (
        [Id] uniqueidentifier NOT NULL,
        [BookingId] uniqueidentifier NOT NULL,
        [FileName] nvarchar(120) NOT NULL,
        [ContentType] nvarchar(40) NOT NULL,
        [Hash] nvarchar(64) NOT NULL,
        [Size] int NOT NULL,
        [CreatedAt] datetimeoffset NOT NULL,
        CONSTRAINT [PK_BookingProof] PRIMARY KEY ([Id]),
        CONSTRAINT [CK_BookingProof_Size] CHECK ([Size] BETWEEN 1 AND 5242880 AND [ContentType] IN ('image/png','image/jpeg')),
        CONSTRAINT [FK_BookingProof_Bookings_BookingId] FOREIGN KEY ([BookingId]) REFERENCES [Bookings] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127201512_BookingTransferPayments'
)
BEGIN
    CREATE TABLE [BookingTransfer] (
        [BookingId] uniqueidentifier NOT NULL,
        [Bank] nvarchar(80) NOT NULL,
        [Holder] nvarchar(100) NOT NULL,
        [Account] nvarchar(30) NOT NULL,
        [BankRevision] nvarchar(64) NOT NULL,
        [State] nvarchar(20) NOT NULL,
        [ReviewNote] nvarchar(300) NOT NULL,
        [CurrentProofId] uniqueidentifier NULL,
        CONSTRAINT [PK_BookingTransfer] PRIMARY KEY ([BookingId]),
        CONSTRAINT [CK_BookingTransfer_State] CHECK ([State] IN ('awaiting_proof','pending','rejected','paid') AND ([State]='awaiting_proof' OR [CurrentProofId] IS NOT NULL)),
        CONSTRAINT [FK_BookingTransfer_Bookings_BookingId] FOREIGN KEY ([BookingId]) REFERENCES [Bookings] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127201512_BookingTransferPayments'
)
BEGIN
    CREATE TABLE [OwnerBankAccount] (
        [OwnerId] uniqueidentifier NOT NULL,
        [Bank] nvarchar(80) NOT NULL,
        [Holder] nvarchar(100) NOT NULL,
        [Account] nvarchar(30) NOT NULL,
        [Enabled] bit NOT NULL,
        [Revision] rowversion NOT NULL,
        CONSTRAINT [PK_OwnerBankAccount] PRIMARY KEY ([OwnerId]),
        CONSTRAINT [FK_OwnerBankAccount_Users_OwnerId] FOREIGN KEY ([OwnerId]) REFERENCES [Users] ([Id]) ON DELETE NO ACTION
    );
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127201512_BookingTransferPayments'
)
BEGIN
    CREATE INDEX [IX_BookingPaymentAction_ActorId] ON [BookingPaymentAction] ([ActorId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127201512_BookingTransferPayments'
)
BEGIN
    CREATE INDEX [IX_BookingPaymentAction_BookingId] ON [BookingPaymentAction] ([BookingId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127201512_BookingTransferPayments'
)
BEGIN
    CREATE INDEX [IX_BookingProof_BookingId] ON [BookingProof] ([BookingId]);
END;

IF NOT EXISTS (
    SELECT * FROM [__EFMigrationsHistory]
    WHERE [MigrationId] = N'20261127201512_BookingTransferPayments'
)
BEGIN
    INSERT INTO [__EFMigrationsHistory] ([MigrationId], [ProductVersion])
    VALUES (N'20261127201512_BookingTransferPayments', N'10.0.13');
END;

COMMIT;
GO

