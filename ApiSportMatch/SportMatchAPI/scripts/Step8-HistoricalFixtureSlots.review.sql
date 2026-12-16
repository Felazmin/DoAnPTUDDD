-- REVIEW ONLY by default. Requires explicit approval to use booking snapshots as authority.
-- Change @Apply to 1 ONLY after a fresh COPY_ONLY/CHECKSUM backup and VERIFYONLY.
SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME()<>N'SportMatchDb' THROW 51250,'Wrong database.',1;
DECLARE @Apply bit=0;
DECLARE @VerifiedBackup nvarchar(4000)=N'';
DECLARE @Expected TABLE(Id uniqueidentifier PRIMARY KEY,CourtId int,Date date,StartHour int,Hours int,Revision binary(8));
INSERT INTO @Expected VALUES
 ('91B850B6-BC44-4E8D-827C-0A361068ABEA',95,'2026-11-26',12,1,0x000000000000c8a9),
 ('D95A56C7-5F9A-4355-92ED-12B21BD8201C',105,'2026-11-26',19,1,0x000000000000ca26),
 ('E9882234-A567-4AF1-8FF7-1E3DB02E4FEE',99,'2026-11-25',10,1,0x000000000000c990),
 ('E489F4E2-B48C-4C30-AAC8-2D4CD406C3B4',45,'2026-11-25',19,1,0x000000000000c4ef),
 ('C5810025-5711-453A-82DB-55169948905E',12,'2026-11-24',21,1,0x000000000000950c),
 ('0EC75AF1-5C82-4A04-8758-6265D5203217',60,'2026-11-24',11,1,0x000000000000c88b),
 ('E2245A50-5EE9-4041-865B-7C46D6733597',60,'2026-11-24',10,1,0x000000000000c888),
 ('9BD11C72-B159-4181-904B-8AC86155E34A',44,'2026-11-25',18,1,0x000000000000c4c3),
 ('DB1FC15E-C5D6-448F-BA68-AA6B27529EB6',109,'2026-11-27',10,1,0x000000000000cbd7),
 ('F3E41E72-C9A3-4876-B586-BDDA4DCC5C28',98,'2026-11-26',18,1,0x000000000000c97e),
 ('356A5D1C-23D1-413D-B587-C38FF3853C77',94,'2026-11-25',10,1,0x000000000000c877),
 ('262C2495-A86C-45DB-82D1-C4049DFEABEF',106,'2026-11-25',10,1,0x000000000000ca51),
 ('D74C9629-0F00-43F6-ADE0-C4C7CA70F383',91,'2026-11-26',11,1,0x000000000000c74a),
 ('3B3C49E4-934D-44F7-AE6D-CA365E34483D',11,'2026-11-24',20,1,0x00000000000094d1),
 ('4A440191-3FA9-4856-BD71-D32A0AA67C54',21,'2026-11-25',6,1,0x0000000000009821),
 ('E81B4E27-AF6C-47EA-BAB2-D74FD3D11556',19,'2026-11-25',5,1,0x000000000000974b),
 ('7E7FFA7D-4FF9-4C37-AE83-E7848F6D7339',8,'2026-11-24',22,1,0x000000000000948e),
 ('EA3BE687-59F5-4385-B614-E91BA83D9D9D',18,'2026-11-25',5,1,0x0000000000009721);
-- Read-only preview: all 18 historical bookings, no booking/payment changes.
SELECT e.Id,e.Date,e.StartHour,e.Hours,v.Name AS VenueName,
 (SELECT COUNT(*) FROM dbo.BookingSlots s WHERE s.BookingId=e.Id) AS ExistingSlots
FROM @Expected e JOIN dbo.Bookings b ON b.Id=e.Id JOIN dbo.Courts c ON c.Id=b.CourtId JOIN dbo.Venues v ON v.Id=c.VenueId ORDER BY e.Id;
IF @Apply=0 RETURN;
IF LEN(@VerifiedBackup)=0 OR NOT EXISTS(
 SELECT 1 FROM msdb.dbo.backupset b JOIN msdb.dbo.backupmediafamily m ON m.media_set_id=b.media_set_id
 WHERE b.database_name=N'SportMatchDb' AND b.is_copy_only=1 AND b.has_backup_checksums=1 AND b.backup_finish_date>=DATEADD(hour,-1,GETDATE()) AND m.physical_device_name=@VerifiedBackup
) THROW 51251,'A fresh verified COPY_ONLY/CHECKSUM backup is required.',1;
BEGIN TRANSACTION;
DECLARE @venue nvarchar(80),@lockResult int;
DECLARE venue_cursor CURSOR LOCAL FAST_FORWARD FOR SELECT DISTINCT c.VenueId FROM @Expected e JOIN dbo.Courts c ON c.Id=e.CourtId ORDER BY c.VenueId;
OPEN venue_cursor;
FETCH NEXT FROM venue_cursor INTO @venue;
WHILE @@FETCH_STATUS=0 BEGIN
 DECLARE @resource nvarchar(255)=N'SportMatch:venue:'+@venue;
 EXEC @lockResult=sys.sp_getapplock @Resource=@resource,@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000;
 IF @lockResult<0 THROW 51252,'Venue is busy; retry later.',1;
 FETCH NEXT FROM venue_cursor INTO @venue;
END;
CLOSE venue_cursor; DEALLOCATE venue_cursor;
IF (SELECT COUNT(*) FROM dbo.Bookings b WITH(UPDLOCK,HOLDLOCK) JOIN @Expected e ON e.Id=b.Id
 WHERE b.Revision=e.Revision AND b.CourtId=e.CourtId AND b.Date=e.Date AND b.StartHour=e.StartHour AND b.Hours=e.Hours AND b.CancelledAt IS NULL)<>18
 THROW 51253,'Booking snapshots changed; regenerate and review the plan.',1;
IF EXISTS(SELECT 1 FROM @Expected WHERE Date>=CONVERT(date,SWITCHOFFSET(SYSDATETIMEOFFSET(),'+07:00')))
 THROW 51254,'This plan must not change current/future bookings.',1;
DECLARE @Wanted TABLE(BookingId uniqueidentifier,CourtId int,Date date,Hour int,PRIMARY KEY(CourtId,Date,Hour));
INSERT INTO @Wanted SELECT e.Id,e.CourtId,e.Date,e.StartHour+n.n FROM @Expected e CROSS JOIN(VALUES(0),(1),(2),(3)) n(n) WHERE n.n<e.Hours;
IF EXISTS(SELECT 1 FROM @Wanted w JOIN dbo.BookingSlots s WITH(UPDLOCK,HOLDLOCK) ON s.CourtId=w.CourtId AND s.Date=w.Date AND s.Hour=w.Hour WHERE s.BookingId<>w.BookingId)
 OR EXISTS(SELECT 1 FROM @Wanted w JOIN dbo.CourtBlocks c WITH(UPDLOCK,HOLDLOCK) ON c.CourtId=w.CourtId AND c.Date=w.Date AND w.Hour>=c.StartHour AND w.Hour<c.StartHour+c.Hours)
 THROW 51255,'Desired slots conflict with another booking/block.',1;
DELETE s FROM dbo.BookingSlots s JOIN @Expected e ON e.Id=s.BookingId
 WHERE s.CourtId<>e.CourtId OR s.Date<>e.Date OR s.Hour<e.StartHour OR s.Hour>=e.StartHour+e.Hours;
IF @@ROWCOUNT<>16 THROW 51256,'Unexpected stale-slot count; rollback required.',1;
INSERT INTO dbo.BookingSlots(CourtId,Date,Hour,BookingId)
 SELECT w.CourtId,w.Date,w.Hour,w.BookingId FROM @Wanted w
 WHERE NOT EXISTS(SELECT 1 FROM dbo.BookingSlots s WHERE s.CourtId=w.CourtId AND s.Date=w.Date AND s.Hour=w.Hour);
IF @@ROWCOUNT<>18 THROW 51257,'Unexpected inserted-slot count; rollback required.',1;
COMMIT;
PRINT 'Synchronized 18 historical bookings: replaced 16 stale slots and added 2 missing slots. Booking/payment rows unchanged.';
