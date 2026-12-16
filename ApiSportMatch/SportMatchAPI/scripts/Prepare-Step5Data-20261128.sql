SET NOCOUNT ON;
SET XACT_ABORT ON;
IF DB_NAME()<>N'SportMatchDb' THROW 51101,'Wrong database; no data added.',1;
IF CONVERT(date,SWITCHOFFSET(SYSDATETIMEOFFSET(),'+07:00'))<>CONVERT(date,'20261128') THROW 51102,'This dated data set is only prepared for 28-29 November 2026.',1;
DECLARE @venue nvarchar(80)=N'cong-thuong-api',@owner uniqueidentifier;
SELECT @owner=v.OwnerId FROM dbo.Venues v JOIN dbo.Users u ON u.Id=v.OwnerId WHERE v.Id=@venue AND v.Active=1 AND v.HasPublished=1 AND v.AdminSuspended=0 AND u.Active=1 AND u.Identifier='owner@nvh.demo';
IF @owner IS NULL THROW 51103,'Expected active owner/venue not found.',1;
DECLARE @bookings TABLE(Id uniqueidentifier,Day date,CourtId int,Hour int,Identifier nvarchar(160));
INSERT INTO @bookings VALUES
('05266f8d-b478-55d0-9e8f-72357ef87e1f','2026-11-28',1,9,'demo@nvh.vn'),
('5f9002a1-11ea-59ea-9f6f-ac7969711367','2026-11-28',2,10,'minhphat@nvh.demo'),
('5ffa73ce-422c-55f4-bedb-1d56bd61379a','2026-11-29',1,9,'demo@nvh.vn'),
('46f16a37-3f71-5c49-9b15-5fd0b31f7605','2026-11-29',2,10,'minhphat@nvh.demo');
DECLARE @shifts TABLE(Id uniqueidentifier,Day date,Identifier nvarchar(160));
INSERT INTO @shifts VALUES
('1b87fe84-5f9d-5334-b105-7ab8421df868','2026-11-28','0909000001'),
('40a83ff3-4fd4-57ef-a090-0d4fd3b019c1','2026-11-28','0909000002'),
('75b9b4ac-6ffb-5ed5-8a5d-690a0cc11bc1','2026-11-28','0909000003'),
('dcaf95e6-7af4-508a-8df9-bb87ce433b1a','2026-11-29','0909000001'),
('b1405ce2-d852-5503-ac22-4000c6c07045','2026-11-29','0909000002'),
('daf8c5ee-78a7-56f8-bf9c-c81ab1514afd','2026-11-29','0909000003');
BEGIN TRANSACTION;
DECLARE @staff uniqueidentifier,@lock int;
DECLARE employeeLocks CURSOR LOCAL FAST_FORWARD FOR SELECT DISTINCT u.Id FROM dbo.Users u JOIN @shifts s ON s.Identifier=u.Identifier ORDER BY u.Id;
OPEN employeeLocks;FETCH NEXT FROM employeeLocks INTO @staff;
WHILE @@FETCH_STATUS=0 BEGIN
  DECLARE @staffResource nvarchar(255)=N'SportMatch:employee:'+CONVERT(nvarchar(36),@staff);
  EXEC @lock=sys.sp_getapplock @Resource=@staffResource,@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000;
  IF @lock<0 THROW 51104,'Employee busy; rolled back.',1;
  FETCH NEXT FROM employeeLocks INTO @staff;
END;
CLOSE employeeLocks;DEALLOCATE employeeLocks;
DECLARE @venueResource nvarchar(255)=N'SportMatch:venue:'+@venue;
EXEC @lock=sys.sp_getapplock @Resource=@venueResource,@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000;
IF @lock<0 THROW 51105,'Venue busy; rolled back.',1;
IF EXISTS(SELECT 1 FROM @shifts s WHERE NOT EXISTS(SELECT 1 FROM dbo.Users u JOIN dbo.StaffProfiles p ON p.UserId=u.Id JOIN dbo.StaffVenues sv ON sv.UserId=u.Id WHERE u.Identifier=s.Identifier AND u.Active=1 AND u.Role='employee' AND p.OwnerId=@owner AND p.Schedule=1 AND sv.VenueId=@venue)) THROW 51106,'Employee assignment changed; no data added.',1;
IF EXISTS(SELECT 1 FROM @bookings x WHERE NOT EXISTS(SELECT 1 FROM dbo.Users u WHERE u.Identifier=x.Identifier AND u.Active=1 AND u.Role='customer' AND u.Phone IS NOT NULL AND LEN(u.Phone)=10)) THROW 51107,'Demo customer unavailable; no data added.',1;
IF EXISTS(SELECT 1 FROM @bookings x LEFT JOIN dbo.Courts c ON c.Id=x.CourtId WHERE c.Id IS NULL OR c.VenueId<>@venue OR c.Active=0 OR c.PricePerHour<=0) THROW 51108,'Court is unavailable; no data added.',1;
IF EXISTS(SELECT 1 FROM @bookings x JOIN dbo.Bookings b ON b.Id=x.Id JOIN dbo.Users u ON u.Id=b.CustomerId WHERE b.RequestId<>x.Id OR u.Identifier<>x.Identifier OR b.CourtId<>x.CourtId OR b.Date<>x.Day OR b.StartHour<>x.Hour OR b.Hours<>1) THROW 51109,'Existing ID differs from the prepared booking; no overwrite.',1;
IF EXISTS(SELECT 1 FROM @shifts x JOIN dbo.StaffShifts s ON s.Id=x.Id JOIN dbo.Users u ON u.Id=s.UserId WHERE u.Identifier<>x.Identifier OR s.VenueId<>@venue OR s.Start<>TODATETIMEOFFSET(DATEADD(hour,8,CONVERT(datetime2,x.Day)),'+07:00') OR s.Hours<>8) THROW 51110,'Existing shift ID differs; no overwrite.',1;
IF EXISTS(SELECT 1 FROM @bookings x WHERE NOT EXISTS(SELECT 1 FROM dbo.Bookings b WHERE b.Id=x.Id) AND (TODATETIMEOFFSET(DATEADD(hour,x.Hour,CONVERT(datetime2,x.Day)),'+07:00')<=SYSDATETIMEOFFSET() OR EXISTS(SELECT 1 FROM dbo.BookingSlots s WHERE s.CourtId=x.CourtId AND s.Date=x.Day AND s.Hour=x.Hour) OR EXISTS(SELECT 1 FROM dbo.CourtBlocks cb WHERE cb.CourtId=x.CourtId AND cb.Date=x.Day AND cb.StartHour<x.Hour+1 AND x.Hour<cb.StartHour+cb.Hours))) THROW 51111,'A requested hour is occupied or has passed; no data added.',1;
IF EXISTS(SELECT 1 FROM @shifts x JOIN dbo.Users u ON u.Identifier=x.Identifier WHERE NOT EXISTS(SELECT 1 FROM dbo.StaffShifts s WHERE s.Id=x.Id) AND EXISTS(SELECT 1 FROM dbo.StaffShifts s WHERE s.UserId=u.Id AND s.Cancelled=0 AND s.Start<TODATETIMEOFFSET(DATEADD(hour,16,CONVERT(datetime2,x.Day)),'+07:00') AND DATEADD(hour,s.Hours,s.Start)>TODATETIMEOFFSET(DATEADD(hour,8,CONVERT(datetime2,x.Day)),'+07:00'))) THROW 51112,'Shift overlaps existing assignment; no data added.',1;
INSERT INTO dbo.StaffShifts(Id,UserId,VenueId,Start,Hours,Cancelled,Note)
SELECT x.Id,u.Id,@venue,TODATETIMEOFFSET(DATEADD(hour,8,CONVERT(datetime2,x.Day)),'+07:00'),8,0,N'Ca trực phục vụ đối chiếu luồng đặt sân và thanh toán ngày 28–29/11.' FROM @shifts x JOIN dbo.Users u ON u.Identifier=x.Identifier WHERE NOT EXISTS(SELECT 1 FROM dbo.StaffShifts s WHERE s.Id=x.Id);
DECLARE @addedShifts int=@@ROWCOUNT;
INSERT INTO dbo.Bookings(Id,CustomerId,RequestId,CourtId,Date,StartHour,Hours,HourlyPrice,Total,ContactName,ContactPhone,CreatedAt,HourlyRatesJson,CancelThresholdHours,CancelMinimumHours,CancelEarlyPercent,CancelLatePercent)
SELECT x.Id,u.Id,x.Id,x.CourtId,x.Day,x.Hour,1,rate.Price,rate.Price,u.DisplayName,u.Phone,SYSDATETIMEOFFSET(),N'['+CONVERT(nvarchar(20),rate.Price)+N']',v.CancelThresholdHours,v.CancelMinimumHours,v.CancelEarlyPercent,v.CancelLatePercent
FROM @bookings x JOIN dbo.Users u ON u.Identifier=x.Identifier JOIN dbo.Courts c ON c.Id=x.CourtId JOIN dbo.Venues v ON v.Id=c.VenueId
OUTER APPLY(SELECT TOP(1) p.Price FROM dbo.PriceBands p WHERE p.CourtId=c.Id AND p.Weekday=DATEDIFF(day,CONVERT(date,'19000101'),x.Day)%7+1 AND x.Day BETWEEN p.FromDate AND p.ToDate AND x.Hour>=p.FromHour AND x.Hour<p.ToHour ORDER BY p.FromDate DESC,p.Id DESC) band
CROSS APPLY(SELECT COALESCE(band.Price,c.PricePerHour) AS Price) rate
WHERE NOT EXISTS(SELECT 1 FROM dbo.Bookings b WHERE b.Id=x.Id);
DECLARE @addedBookings int=@@ROWCOUNT;
INSERT INTO dbo.BookingSlots(CourtId,Date,Hour,BookingId)
SELECT b.CourtId,b.Date,b.StartHour,b.Id FROM @bookings x JOIN dbo.Bookings b ON b.Id=x.Id WHERE b.CancelledAt IS NULL AND NOT EXISTS(SELECT 1 FROM dbo.BookingSlots s WHERE s.BookingId=b.Id);
IF EXISTS(SELECT 1 FROM @bookings x JOIN dbo.Bookings b ON b.Id=x.Id WHERE b.CancelledAt IS NULL AND (SELECT COUNT(*) FROM dbo.BookingSlots s WHERE s.BookingId=b.Id)<>b.Hours) THROW 51113,'Slot validation failed; rolled back.',1;
COMMIT;
SELECT @addedBookings AS AddedBookings,@addedShifts AS AddedShifts;
SELECT b.Date,c.Name AS Court,b.StartHour,b.Hours,b.Total,u.Identifier,b.PaidAt,b.Attendance,b.Id FROM @bookings x JOIN dbo.Bookings b ON b.Id=x.Id JOIN dbo.Courts c ON c.Id=b.CourtId JOIN dbo.Users u ON u.Id=b.CustomerId ORDER BY b.Date,b.StartHour;
SELECT CONVERT(date,SWITCHOFFSET(s.Start,'+07:00')) AS Day,u.Identifier,s.Start,s.Hours FROM @shifts x JOIN dbo.StaffShifts s ON s.Id=x.Id JOIN dbo.Users u ON u.Id=s.UserId ORDER BY s.Start,u.Identifier;
