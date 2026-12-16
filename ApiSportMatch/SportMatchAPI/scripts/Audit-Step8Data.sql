SET NOCOUNT ON;
IF DB_NAME()<>N'SportMatchDb' THROW 51250,'Wrong database for read-only audit.',1;
DECLARE @today date=CONVERT(date,SWITCHOFFSET(SYSDATETIMEOFFSET(),'+07:00'));
DECLARE @checks TABLE(Code nvarchar(80),Severity nvarchar(20),[Count] bigint);
INSERT INTO @checks
SELECT 'ActiveBookingSlotCountMismatch','error',COUNT_BIG(*) FROM dbo.Bookings b WHERE b.CancelledAt IS NULL AND (SELECT COUNT(*) FROM dbo.BookingSlots s WHERE s.BookingId=b.Id)<>b.Hours
UNION ALL SELECT 'CancelledBookingRetainsSlots','error',COUNT_BIG(*) FROM dbo.BookingSlots s JOIN dbo.Bookings b ON b.Id=s.BookingId WHERE b.CancelledAt IS NOT NULL
UNION ALL SELECT 'BookingSlotWrongCourtDateHour','error',COUNT_BIG(*) FROM dbo.BookingSlots s JOIN dbo.Bookings b ON b.Id=s.BookingId WHERE s.CourtId<>b.CourtId OR s.Date<>b.Date OR s.Hour<b.StartHour OR s.Hour>=b.StartHour+b.Hours
UNION ALL SELECT 'SlotOverlapsCourtBlock','error',COUNT_BIG(*) FROM dbo.BookingSlots s JOIN dbo.CourtBlocks c ON c.CourtId=s.CourtId AND c.Date=s.Date AND s.Hour>=c.StartHour AND s.Hour<c.StartHour+c.Hours
UNION ALL SELECT 'BookingNonpositiveTotal','error',COUNT_BIG(*) FROM dbo.Bookings WHERE Total<=0
UNION ALL SELECT 'RefundExceedsDiscountedTotal','error',COUNT_BIG(*) FROM dbo.Bookings WHERE RefundAmount>Total OR RefundAmount<0
UNION ALL SELECT 'RefundRecordedWithoutApprovedPaidCancellation','error',COUNT_BIG(*) FROM dbo.Bookings WHERE RefundedAt IS NOT NULL AND (PaidAt IS NULL OR CancellationState<>'approved' OR CancelledAt IS NULL OR RefundAmount<=0)
UNION ALL SELECT 'UnpaidBookingHasPositiveRefund','error',COUNT_BIG(*) FROM dbo.Bookings WHERE PaidAt IS NULL AND RefundAmount>0
UNION ALL SELECT 'CancellationApprovalStateMismatch','error',COUNT_BIG(*) FROM dbo.Bookings WHERE (CancellationState='approved' AND CancelledAt IS NULL) OR (CancelledAt IS NOT NULL AND CancellationState<>'approved')
UNION ALL SELECT 'VoucherSnapshotTotalMismatch','error',COUNT_BIG(*) FROM dbo.BookingVoucherUse u JOIN dbo.Bookings b ON b.Id=u.BookingId WHERE u.Subtotal-u.Discount<>b.Total OR u.Discount<=0 OR u.Discount>=u.Subtotal
UNION ALL SELECT 'VoucherReleaseWithoutApprovedCancellation','error',COUNT_BIG(*) FROM dbo.BookingVoucherUse u JOIN dbo.Bookings b ON b.Id=u.BookingId WHERE u.ReleasedAt IS NOT NULL AND (b.CancellationState<>'approved' OR b.CancelledAt IS NULL)
UNION ALL SELECT 'ApprovedCancellationVoucherNotReleased','error',COUNT_BIG(*) FROM dbo.BookingVoucherUse u JOIN dbo.Bookings b ON b.Id=u.BookingId WHERE b.CancellationState='approved' AND u.ReleasedAt IS NULL
UNION ALL SELECT 'VoucherGlobalLimitExceeded','error',COUNT_BIG(*) FROM dbo.BookingVoucherCampaign c WHERE (SELECT COUNT(*) FROM dbo.BookingVoucherUse u WHERE u.CampaignId=c.Id AND u.ReleasedAt IS NULL)>c.TotalLimit
UNION ALL SELECT 'VoucherPerCustomerLimitExceeded','error',COUNT_BIG(*) FROM (SELECT u.CampaignId,u.CustomerId FROM dbo.BookingVoucherUse u JOIN dbo.BookingVoucherCampaign c ON c.Id=u.CampaignId WHERE u.ReleasedAt IS NULL GROUP BY u.CampaignId,u.CustomerId HAVING COUNT(*)>MAX(c.PerCustomerLimit)) a
UNION ALL SELECT 'TransferPaidStateMismatch','error',COUNT_BIG(*) FROM dbo.BookingTransfer t JOIN dbo.Bookings b ON b.Id=t.BookingId WHERE (t.State='paid' AND b.PaidAt IS NULL) OR (t.State<>'paid' AND b.PaidAt IS NOT NULL)
UNION ALL SELECT 'TransferCurrentProofMissingOrForeign','error',COUNT_BIG(*) FROM dbo.BookingTransfer t WHERE t.CurrentProofId IS NOT NULL AND NOT EXISTS(SELECT 1 FROM dbo.BookingProof p WHERE p.Id=t.CurrentProofId AND p.BookingId=t.BookingId)
UNION ALL SELECT 'ActiveCourtInvalidPrice','error',COUNT_BIG(*) FROM dbo.Courts WHERE Active=1 AND PricePerHour<=0
UNION ALL SELECT 'VenueInvalidOpeningHours','error',COUNT_BIG(*) FROM dbo.Venues WHERE OpenHour<0 OR CloseHour>24 OR OpenHour>=CloseHour
UNION ALL SELECT 'StaffVenueOwnerMismatch','error',COUNT_BIG(*) FROM dbo.StaffVenues s JOIN dbo.StaffProfiles p ON p.UserId=s.UserId JOIN dbo.Venues v ON v.Id=s.VenueId WHERE p.OwnerId<>v.OwnerId
UNION ALL SELECT 'StaffProfileUserNotEmployee','error',COUNT_BIG(*) FROM dbo.StaffProfiles p JOIN dbo.Users u ON u.Id=p.UserId WHERE u.Role<>'employee'
UNION ALL SELECT 'ActiveEmployeeMissingProfile','error',COUNT_BIG(*) FROM dbo.Users u WHERE Role='employee' AND Active=1 AND NOT EXISTS(SELECT 1 FROM dbo.StaffProfiles p WHERE p.UserId=u.Id)
UNION ALL SELECT 'SubmissionMultiplePendingPerVenue','error',COUNT_BIG(*) FROM (SELECT VenueId FROM dbo.VenueSubmissions WHERE State='pending' GROUP BY VenueId HAVING COUNT(*)>1) p
UNION ALL SELECT 'SocialRefundExceedsTotal','error',COUNT_BIG(*) FROM dbo.SocialOrders WHERE RefundAmount>Total OR RefundAmount<0 OR PaidAt IS NULL AND RefundAmount>0
UNION ALL SELECT 'TournamentRefundExceedsTotal','error',COUNT_BIG(*) FROM dbo.TournamentOrders WHERE RefundAmount>Total OR RefundAmount<0 OR PaidAt IS NULL AND RefundAmount>0
UNION ALL SELECT 'SocialPaidStateMismatch','error',COUNT_BIG(*) FROM dbo.SocialOrders WHERE PaymentState='paid' AND PaidAt IS NULL OR PaymentState<>'paid' AND PaidAt IS NOT NULL
UNION ALL SELECT 'TournamentPaidStateMismatch','error',COUNT_BIG(*) FROM dbo.TournamentOrders WHERE PaymentState='paid' AND PaidAt IS NULL OR PaymentState<>'paid' AND PaidAt IS NOT NULL
UNION ALL SELECT 'EnabledForeignOrUntrustedConstraints','error',COUNT_BIG(*) FROM sys.foreign_keys WHERE is_disabled=1 OR is_not_trusted=1
UNION ALL SELECT 'DisabledOrUntrustedCheckConstraints','error',COUNT_BIG(*) FROM sys.check_constraints WHERE is_disabled=1 OR is_not_trusted=1
UNION ALL SELECT 'PublicVenueMissingAddressSportPhone','warning',COUNT_BIG(*) FROM dbo.Venues v JOIN dbo.Users u ON u.Id=v.OwnerId WHERE v.Active=1 AND v.HasPublished=1 AND v.AdminSuspended=0 AND u.Active=1 AND (LEN(LTRIM(RTRIM(v.Address)))<5 OR LEN(LTRIM(RTRIM(v.Sport)))=0 OR LEN(LTRIM(RTRIM(v.Phone)))<9)
UNION ALL SELECT 'PublicVenueHasNoActiveCourt','warning',COUNT_BIG(*) FROM dbo.Venues v JOIN dbo.Users u ON u.Id=v.OwnerId WHERE v.Active=1 AND v.HasPublished=1 AND v.AdminSuspended=0 AND u.Active=1 AND NOT EXISTS(SELECT 1 FROM dbo.Courts c WHERE c.VenueId=v.Id AND c.Active=1)
UNION ALL SELECT 'UserRegistrationDateMissing','info',COUNT_BIG(*) FROM dbo.Users WHERE RegisteredAt IS NULL
UNION ALL SELECT 'PublicVenueNoCoverImage','info',COUNT_BIG(*) FROM dbo.Venues v JOIN dbo.Users u ON u.Id=v.OwnerId WHERE v.Active=1 AND v.HasPublished=1 AND v.AdminSuspended=0 AND u.Active=1 AND v.CoverFileId IS NULL;

SELECT
 DB_NAME() AS databaseName, @today AS vietnamDate,
 JSON_QUERY((SELECT COUNT_BIG(*) AS usersCount,(SELECT COUNT_BIG(*) FROM dbo.Bookings) AS bookingsCount,(SELECT COUNT_BIG(*) FROM dbo.Venues) AS venuesCount,(SELECT COUNT_BIG(*) FROM dbo.BookingVoucherCampaign) AS voucherCampaigns,(SELECT COUNT_BIG(*) FROM dbo.BookingVoucherUse) AS voucherUses,(SELECT COUNT_BIG(*) FROM dbo.ManagedCourtType) AS courtTypes,(SELECT COUNT_BIG(*) FROM dbo.OwnerBankAccount WHERE Enabled=1) AS enabledBankAccounts FROM dbo.Users FOR JSON PATH,WITHOUT_ARRAY_WRAPPER)) AS totals,
 JSON_QUERY((SELECT Role AS role,COUNT_BIG(*) AS total,SUM(CONVERT(bigint,Active)) AS active FROM dbo.Users GROUP BY Role FOR JSON PATH)) AS roles,
 JSON_QUERY((SELECT Code AS code,Severity AS severity,[Count] AS count FROM @checks ORDER BY Severity,Code FOR JSON PATH)) AS checks,
 JSON_QUERY((SELECT
   (SELECT COUNT_BIG(*) FROM dbo.Users WHERE Identifier IN('admin@nvh.demo','demo@nvh.vn','minhphat@nvh.demo','owner@nvh.demo','other-owner@nvh.demo','0909000001','0909000002','0909000003')) AS knownSeederIdentities,
   (SELECT COUNT_BIG(*) FROM dbo.Users WHERE DisplayName COLLATE Latin1_General_100_CI_AI LIKE N'%kiem thu%' OR DisplayName LIKE N'%fixture%' OR DisplayName LIKE N'%isolation%' OR DisplayName LIKE N'test %' OR DisplayName LIKE N'[[]test]%') AS testLabeledUserCandidates,
   (SELECT COUNT_BIG(*) FROM dbo.Venues WHERE Name COLLATE Latin1_General_100_CI_AI LIKE N'%kiem thu%' OR Name LIKE N'%fixture%' OR Name LIKE N'%isolation%' OR Name LIKE N'test %' OR Name LIKE N'[[]test]%') AS testLabeledVenueCandidates,
   (SELECT COUNT_BIG(*) FROM dbo.Venues v JOIN dbo.Users u ON u.Id=v.OwnerId WHERE v.Active=1 AND v.HasPublished=1 AND v.AdminSuspended=0 AND u.Active=1 AND (v.Name COLLATE Latin1_General_100_CI_AI LIKE N'%kiem thu%' OR v.Name LIKE N'%fixture%' OR v.Name LIKE N'%isolation%' OR v.Name LIKE N'test %' OR v.Name LIKE N'[[]test]%')) AS publiclyVisibleTestLabeledVenueCandidates
 FOR JSON PATH,WITHOUT_ARRAY_WRAPPER)) AS classification,
 JSON_QUERY((SELECT d.day,
   (SELECT COUNT(*) FROM dbo.Bookings b JOIN dbo.Courts c ON c.Id=b.CourtId WHERE c.VenueId='cong-thuong-api' AND b.Date=d.day AND b.CancelledAt IS NULL) AS activePrimaryVenueBookings,
   (SELECT COUNT(*) FROM dbo.StaffShifts s WHERE s.VenueId='cong-thuong-api' AND CONVERT(date,SWITCHOFFSET(s.Start,'+07:00'))=d.day AND s.Cancelled=0) AS primaryVenueShifts,
   (SELECT COUNT(*) FROM dbo.SocialEvents e WHERE CONVERT(date,SWITCHOFFSET(e.Start,'+07:00'))=d.day AND e.Active=1 AND e.CancelledAt IS NULL) AS enabledSocialEvents,
   (SELECT COUNT(*) FROM dbo.TournamentEvents e WHERE CONVERT(date,SWITCHOFFSET(e.Start,'+07:00'))=d.day AND e.Active=1 AND e.CancelledAt IS NULL) AS enabledTournamentEvents
 FROM (VALUES(@today),(DATEADD(day,1,@today))) d(day) FOR JSON PATH)) AS demoReadiness,
 (SELECT TOP(1) MigrationId FROM dbo.__EFMigrationsHistory ORDER BY MigrationId DESC) AS latestMigration
FOR JSON PATH,WITHOUT_ARRAY_WRAPPER;
