using Microsoft.EntityFrameworkCore;

namespace SportMatchAPI.Data;

public sealed class ApiUser
{
    public Guid? AvatarFileId { get; set; }
    public int SecurityVersion { get; set; }
    public string? Email { get; set; }
    public int? BirthYear { get; set; }
    public DateTimeOffset? RegisteredAt { get; set; }
    public byte[] Revision { get; set; }=[];
    public string RecoveryHash { get; set; }="";
    public int RecoveryFailures { get; set; }
    public DateTimeOffset? RecoveryLockedUntil { get; set; }
    public Guid? LastResetRequestId { get; set; }
    public string LastResetCodeHash { get; set; }="";
    public Guid Id { get; set; }
    public required string Identifier { get; set; }
    public string? Phone { get; set; }
    public required string DisplayName { get; set; }
    public required string PasswordHash { get; set; }
    public required string Role { get; set; }
    public bool Active { get; set; } = true;
}

public sealed class Venue
{
    public bool HasPublished { get; set; }
    public bool AdminSuspended { get; set; }
    public string ReviewState { get; set; } = "draft";
    public string ReviewNote { get; set; } = "";
    public string? DraftJson { get; set; }
    public Guid? CoverFileId { get; set; }
    public int CancelThresholdHours { get; set; } = 2;
    public int CancelMinimumHours { get; set; }
    public int CancelEarlyPercent { get; set; } = 95;
    public int CancelLatePercent { get; set; } = 50;
    public required string Id { get; set; }
    public required string Name { get; set; }
    public Guid OwnerId { get; set; }
    public int OpenHour { get; set; }
    public int CloseHour { get; set; }
    public string Address { get; set; } = "";
    public string Sport { get; set; } = "Cầu lông";
    public string Phone { get; set; } = "";
    public bool Active { get; set; } = true;
    public byte[] Revision { get; set; } = [];
}

public sealed class Court
{
    public int Id { get; set; }
    public required string VenueId { get; set; }
    public required string Name { get; set; }
    public int PricePerHour { get; set; }
    public bool Active { get; set; } = true;
    public byte[] Revision { get; set; } = [];
}

public sealed class PriceBand
{
    public int Id { get; set; }
    public int CourtId { get; set; }
    public int Weekday { get; set; } // ISO: Monday 1 .. Sunday 7
    public int FromHour { get; set; }
    public int ToHour { get; set; }
    public DateOnly FromDate { get; set; }
    public DateOnly ToDate { get; set; }
    public int Price { get; set; }
}

public sealed class CourtBlock
{
    public Guid Id { get; set; }
    public int CourtId { get; set; }
    public DateOnly Date { get; set; }
    public int StartHour { get; set; }
    public int Hours { get; set; }
    public required string Reason { get; set; }
    public byte[] Revision { get; set; } = [];
}

public sealed class Booking
{
    public string Attendance { get; set; } = "pending";
    public Guid? AttendanceBy { get; set; }
    public DateTimeOffset? AttendanceAt { get; set; }
    public int CancelThresholdHours { get; set; } = 2;
    public int CancelMinimumHours { get; set; }
    public int CancelEarlyPercent { get; set; } = 95;
    public int CancelLatePercent { get; set; } = 50;
    public string CancellationState { get; set; } = "none";
    public Guid? CancellationRequestId { get; set; }
    public DateTimeOffset? CancellationRequestedAt { get; set; }
    public string CancellationReason { get; set; } = "";
    public Guid? CancellationDecisionId { get; set; }
    public string CancellationReviewNote { get; set; } = "";
    public DateTimeOffset? CancellationReviewedAt { get; set; }
    public Guid? CancellationReviewedBy { get; set; }
    public DateTimeOffset? CancelledAt { get; set; }
    public int RefundAmount { get; set; }
    public Guid? RefundRequestId { get; set; }
    public DateTimeOffset? RefundedAt { get; set; }
    public Guid? RefundedBy { get; set; }
    public string RefundMethod { get; set; } = "";
    public string RefundReference { get; set; } = "";
    public Guid Id { get; set; }
    public Guid CustomerId { get; set; }
    public Guid RequestId { get; set; }
    public int CourtId { get; set; }
    public DateOnly Date { get; set; }
    public int StartHour { get; set; }
    public int Hours { get; set; }
    public int HourlyPrice { get; set; }
    public int Total { get; set; }
    public required string ContactName { get; set; }
    public required string ContactPhone { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset? PaidAt { get; set; }
    public Guid? PaidBy { get; set; }
    public byte[] Revision { get; set; } = [];
    public string HourlyRatesJson { get; set; } = "[]";
}

public sealed class BookingSlot
{
    public int CourtId { get; set; }
    public DateOnly Date { get; set; }
    public int Hour { get; set; }
    public Guid BookingId { get; set; }
}

public sealed class StaffProfile {
    public Guid UserId { get; set; }
    public Guid OwnerId { get; set; }
    public string Position { get; set; } = "Nhân viên sân";
    public bool Schedule { get; set; }
    public bool Attendance { get; set; }
    public bool Onsite { get; set; }
    public bool Refund { get; set; }
    public bool Reports { get; set; }
    public byte[] Revision { get; set; }=[];
}
public sealed class StaffVenue { public Guid UserId { get; set; } public required string VenueId { get; set; } }
public sealed class StaffShift {
    public DateTimeOffset? CheckedInAt {get;set;}
    public DateTimeOffset? CheckedOutAt {get;set;}
    public Guid? CheckInRequestId {get;set;}
    public Guid? CheckOutRequestId {get;set;}
    public Guid Id { get; set; }
    public Guid UserId { get; set; }
    public required string VenueId { get; set; }
    public DateTimeOffset Start { get; set; }
    public int Hours { get; set; }
    public bool Cancelled { get; set; }
    public string Note { get; set; }="";
    public byte[] Revision { get; set; }=[];
}

public sealed class SportMatchDbContext(DbContextOptions<SportMatchDbContext> options)
    : DbContext(options)
{
    public DbSet<VenueSubmission> VenueSubmissions => Set<VenueSubmission>();
    public DbSet<SubmissionFile> SubmissionFiles => Set<SubmissionFile>();
    public DbSet<AdminAction> AdminActions => Set<AdminAction>();
    public DbSet<TournamentEvent> TournamentEvents => Set<TournamentEvent>();
    public DbSet<TournamentCourt> TournamentCourts => Set<TournamentCourt>();
    public DbSet<TournamentOrder> TournamentOrders => Set<TournamentOrder>();
    public DbSet<TournamentProof> TournamentProofs => Set<TournamentProof>();
    public DbSet<TournamentAction> TournamentActions => Set<TournamentAction>();
    public DbSet<TournamentMatch> TournamentMatches => Set<TournamentMatch>();
    public DbSet<TournamentMatchAction> TournamentMatchActions => Set<TournamentMatchAction>();
    public DbSet<SocialEvent> SocialEvents => Set<SocialEvent>();
    public DbSet<SocialCourt> SocialCourts => Set<SocialCourt>();
    public DbSet<SocialOrder> SocialOrders => Set<SocialOrder>();
    public DbSet<SocialProof> SocialProofs => Set<SocialProof>();
    public DbSet<SocialAction> SocialActions => Set<SocialAction>();
    public DbSet<ApiUser> Users => Set<ApiUser>();
    public DbSet<MediaFile> MediaFiles => Set<MediaFile>();
    public DbSet<Venue> Venues => Set<Venue>();
    public DbSet<Court> Courts => Set<Court>();
    public DbSet<Booking> Bookings => Set<Booking>();
    public DbSet<BookingSlot> BookingSlots => Set<BookingSlot>();
    public DbSet<PriceBand> PriceBands => Set<PriceBand>();
    public DbSet<CourtBlock> CourtBlocks => Set<CourtBlock>();
    public DbSet<StaffProfile> StaffProfiles => Set<StaffProfile>();
    public DbSet<StaffVenue> StaffVenues => Set<StaffVenue>();
    public DbSet<ShiftChange> ShiftChanges => Set<ShiftChange>();
    public DbSet<StaffShift> StaffShifts => Set<StaffShift>();

    public override int SaveChanges(bool acceptAllChangesOnSuccess)
    {
        using var own = Database.CurrentTransaction is null ? Database.BeginTransaction() : null;
        Database.ExecuteSqlRaw("DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource='SportMatch:communication:notice-append',@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000; IF @r<0 THROW 51008,'Notice append busy.',1;");
        CommunicationNotices.Capture(this);
        LiveChanges.Capture(this);
        PushModels.Capture(this);
        var count=base.SaveChanges(acceptAllChangesOnSuccess);own?.Commit();return count;
    }
    public override async Task<int> SaveChangesAsync(bool acceptAllChangesOnSuccess,CancellationToken ct=default)
    {
        await using var own = Database.CurrentTransaction is null ? await Database.BeginTransactionAsync(ct) : null;
        await CommunicationModels.Lock(this,"notice-append",ct);
        CommunicationNotices.Capture(this);
        LiveChanges.Capture(this);
        PushModels.Capture(this);
        var count=await base.SaveChangesAsync(acceptAllChangesOnSuccess,ct);
        if(own is not null)await own.CommitAsync(ct);return count;
    }
    protected override void OnModelCreating(ModelBuilder model)
    {
        RoleCatalog.Configure(model);
        VoucherRules.Configure(model);
        BookingPaymentModels.Configure(model);
        CommunicationModels.Configure(model);
        LiveChanges.Configure(model);
        PushModels.Configure(model);
        FirebaseIdentityModels.Configure(model);
        ApiSession.Configure(model);
        EngagementModels.Configure(model);
        ReviewModels.Configure(model);
        ShiftWork.Configure(model);
        SocialRules.Configure(model);
        TournamentRules.Configure(model);
        TournamentMatchModels.Configure(model);
        model.Entity<MediaFile>(e=>{
            e.HasKey(x=>x.Id);e.Property(x=>x.VenueId).HasMaxLength(80);
            e.Property(x=>x.Kind).HasMaxLength(20);e.Property(x=>x.FileName).HasMaxLength(120);e.Property(x=>x.ContentType).HasMaxLength(40);e.Property(x=>x.Hash).HasMaxLength(64);e.Property(x=>x.Revision).IsRowVersion();
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.OwnerId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<Venue>().WithMany().HasForeignKey(x=>x.VenueId).OnDelete(DeleteBehavior.Restrict);
            e.HasIndex(x=>new{x.VenueId,x.Kind,x.CreatedAt});
            e.HasIndex(x=>x.OwnerId).IsUnique().HasFilter("[Kind]='avatar' AND [DeletedAt] IS NULL");
            e.ToTable(t=>t.HasCheckConstraint("CK_Media_Values","[Bytes] BETWEEN 1 AND 10485760 AND (([Kind]='avatar' AND [VenueId] IS NULL) OR ([Kind] IN ('venue_photo','legal_document') AND [VenueId] IS NOT NULL))"));
        });
        model.Entity<ApiUser>().HasOne<MediaFile>().WithMany().HasForeignKey(x=>x.AvatarFileId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<Venue>().HasOne<MediaFile>().WithMany().HasForeignKey(x=>x.CoverFileId).OnDelete(DeleteBehavior.Restrict);
        model.Entity<ApiUser>(e =>
        {
            e.HasKey(x => x.Id);
            e.Property(x=>x.Email).HasMaxLength(160);
            e.HasIndex(x=>x.Email).IsUnique().HasFilter("[Email] IS NOT NULL");
            e.Property(x=>x.Revision).IsRowVersion();
            e.Property(x=>x.RecoveryHash).HasMaxLength(64);
            e.Property(x=>x.LastResetCodeHash).HasMaxLength(64);
            e.ToTable(t=>t.HasCheckConstraint("CK_User_Profile","([BirthYear] IS NULL OR [BirthYear] BETWEEN 1900 AND 2100) AND [RecoveryFailures] BETWEEN 0 AND 5"));
            e.Property(x => x.Identifier).HasMaxLength(160);
            e.HasIndex(x => x.Identifier).IsUnique();
            e.Property(x => x.Phone).HasMaxLength(20);
            e.HasIndex(x => x.Phone).IsUnique().HasFilter("[Phone] IS NOT NULL");
            e.Property(x => x.DisplayName).HasMaxLength(100);
            e.Property(x => x.PasswordHash).HasMaxLength(512);
            e.Property(x => x.Role).HasMaxLength(16);
            e.ToTable(t => t.HasCheckConstraint("CK_User_Role", "[Role] IN ('customer','owner','employee','admin')"));
        });
        model.Entity<Venue>(e =>
        {
            e.Property(x=>x.CancelThresholdHours).HasDefaultValue(2);
            e.Property(x=>x.CancelMinimumHours).HasDefaultValue(0);
            e.Property(x=>x.CancelEarlyPercent).HasDefaultValue(95).HasSentinel(-1);
            e.Property(x=>x.CancelLatePercent).HasDefaultValue(50).HasSentinel(-1);
            e.ToTable(t => t.HasCheckConstraint("CK_Venue_CancelPolicy", "[CancelThresholdHours] BETWEEN 1 AND 168 AND [CancelMinimumHours] BETWEEN 0 AND [CancelThresholdHours] AND [CancelEarlyPercent] BETWEEN 0 AND 100 AND [CancelLatePercent] BETWEEN 0 AND [CancelEarlyPercent]"));
            e.HasKey(x => x.Id);
            e.Property(x => x.Id).HasMaxLength(80);
            e.Property(x => x.Name).HasMaxLength(200);
            e.Property(x => x.Address).HasMaxLength(400);
            e.Property(x => x.Sport).HasMaxLength(40);
            e.Property(x => x.Phone).HasMaxLength(10);
            e.Property(x => x.Revision).IsRowVersion();
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.OwnerId).OnDelete(DeleteBehavior.Restrict);
            e.ToTable(t => t.HasCheckConstraint("CK_Venue_Hours", "[OpenHour] >= 0 AND [CloseHour] <= 24 AND [OpenHour] < [CloseHour]"));
        });
        model.Entity<Court>(e =>
        {
            e.HasKey(x => x.Id);
            e.Property(x => x.Name).HasMaxLength(100);
            e.Property(x => x.VenueId).HasMaxLength(80);
            e.Property(x => x.Revision).IsRowVersion();
            e.HasOne<Venue>().WithMany().HasForeignKey(x => x.VenueId).OnDelete(DeleteBehavior.Restrict);
            e.ToTable(t => t.HasCheckConstraint("CK_Court_Price", "[PricePerHour] > 0"));
        });
        model.Entity<Booking>(e =>
        {
            e.Property(x=>x.Attendance).HasMaxLength(16).HasDefaultValue("pending");
            e.ToTable(t=>t.HasCheckConstraint("CK_Booking_Attendance","[Attendance] IN ('pending','checked_in','completed','absent')"));
            e.Property(x=>x.CancelThresholdHours).HasDefaultValue(2);
            e.Property(x=>x.CancelMinimumHours).HasDefaultValue(0);
            e.Property(x=>x.CancelEarlyPercent).HasDefaultValue(95).HasSentinel(-1);
            e.Property(x=>x.CancelLatePercent).HasDefaultValue(50).HasSentinel(-1);
            e.Property(x => x.CancellationState).HasMaxLength(16).HasDefaultValue("none");
            e.Property(x => x.CancellationReason).HasMaxLength(300);
            e.Property(x => x.CancellationReviewNote).HasMaxLength(300);
            e.Property(x => x.RefundMethod).HasMaxLength(16);
            e.Property(x => x.RefundReference).HasMaxLength(100);
            e.ToTable(t => {
                t.HasCheckConstraint("CK_Booking_CancelPolicy", "[CancelThresholdHours] BETWEEN 1 AND 168 AND [CancelMinimumHours] BETWEEN 0 AND [CancelThresholdHours] AND [CancelEarlyPercent] BETWEEN 0 AND 100 AND [CancelLatePercent] BETWEEN 0 AND [CancelEarlyPercent]");
                t.HasCheckConstraint("CK_Booking_Cancellation", "[CancellationState] IN ('none','requested','rejected','approved') AND (([CancelledAt] IS NULL AND [CancellationState] <> 'approved') OR ([CancelledAt] IS NOT NULL AND [CancellationState] = 'approved'))");
                t.HasCheckConstraint("CK_Booking_Refund", "[RefundAmount] BETWEEN 0 AND [Total] AND ([RefundedAt] IS NULL OR ([CancelledAt] IS NOT NULL AND [PaidAt] IS NOT NULL AND [RefundAmount] > 0 AND [RefundedBy] IS NOT NULL AND [RefundMethod] IN ('cash','transfer')))");
            });
            e.HasKey(x => x.Id);
            e.HasIndex(x => new { x.CustomerId, x.RequestId }).IsUnique();
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.CustomerId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.PaidBy).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<Court>().WithMany().HasForeignKey(x => x.CourtId).OnDelete(DeleteBehavior.Restrict);
            e.Property(x => x.ContactName).HasMaxLength(60);
            e.Property(x => x.ContactPhone).HasMaxLength(10);
            e.Property(x => x.Revision).IsRowVersion();
            e.Property(x => x.HourlyRatesJson).HasMaxLength(100);
            e.ToTable(t =>
            {
                t.HasCheckConstraint("CK_Booking_Time", "[StartHour] >= 0 AND [Hours] BETWEEN 1 AND 4 AND [StartHour] + [Hours] <= 24");
                t.HasCheckConstraint("CK_Booking_Total", "[HourlyPrice] > 0 AND [Total] > 0");
                t.HasCheckConstraint("CK_Booking_Paid", "([PaidAt] IS NULL AND [PaidBy] IS NULL) OR ([PaidAt] IS NOT NULL AND [PaidBy] IS NOT NULL)");
            });
        });
        model.Entity<BookingSlot>(e =>
        {
            // One row per occupied hour makes overlapping multi-hour orders mutually exclusive.
            e.HasKey(x => new { x.CourtId, x.Date, x.Hour });
            e.HasOne<Booking>().WithMany().HasForeignKey(x => x.BookingId).OnDelete(DeleteBehavior.Cascade);
            e.HasOne<Court>().WithMany().HasForeignKey(x => x.CourtId).OnDelete(DeleteBehavior.Restrict);
            e.ToTable(t => t.HasCheckConstraint("CK_Slot_Hour", "[Hour] BETWEEN 0 AND 23"));
        });
        model.Entity<PriceBand>(e => {
            e.HasKey(x => x.Id);
            e.HasOne<Court>().WithMany().HasForeignKey(x => x.CourtId).OnDelete(DeleteBehavior.Restrict);
            e.HasIndex(x => new { x.CourtId, x.Weekday });
            e.ToTable(t => t.HasCheckConstraint("CK_Band_Values", "[Weekday] BETWEEN 1 AND 7 AND [FromHour] >= 0 AND [ToHour] <= 24 AND [FromHour] < [ToHour] AND [FromDate] <= [ToDate] AND [Price] BETWEEN 10000 AND 1000000 AND [Price] % 1000 = 0"));
        });
        model.Entity<CourtBlock>(e => {
            e.HasKey(x => x.Id);
            e.Property(x => x.Reason).HasMaxLength(300);
            e.Property(x => x.Revision).IsRowVersion();
            e.HasIndex(x => new { x.CourtId, x.Date });
            e.HasOne<Court>().WithMany().HasForeignKey(x => x.CourtId).OnDelete(DeleteBehavior.Restrict);
            e.ToTable(t => t.HasCheckConstraint("CK_Block_Time", "[StartHour] >= 0 AND [Hours] BETWEEN 1 AND 24 AND [StartHour] + [Hours] <= 24"));
        });
        model.Entity<StaffProfile>(e=>{
            e.HasKey(x=>x.UserId);e.Property(x=>x.Position).HasMaxLength(80);e.Property(x=>x.Revision).IsRowVersion();
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.UserId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x=>x.OwnerId).OnDelete(DeleteBehavior.Restrict);
            e.ToTable(t=>t.HasCheckConstraint("CK_Staff_Permissions","[Schedule]=1 OR ([Attendance]=0 AND [Onsite]=0 AND [Refund]=0 AND [Reports]=0)"));
        });
        model.Entity<StaffVenue>(e=>{e.HasKey(x=>new{x.UserId,x.VenueId});e.Property(x=>x.VenueId).HasMaxLength(80);
            e.HasOne<StaffProfile>().WithMany().HasForeignKey(x=>x.UserId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<Venue>().WithMany().HasForeignKey(x=>x.VenueId).OnDelete(DeleteBehavior.Restrict);});
        model.Entity<StaffShift>(e=>{e.HasKey(x=>x.Id);e.Property(x=>x.VenueId).HasMaxLength(80);e.Property(x=>x.Note).HasMaxLength(300);e.Property(x=>x.Revision).IsRowVersion();
            e.HasOne<StaffProfile>().WithMany().HasForeignKey(x=>x.UserId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<Venue>().WithMany().HasForeignKey(x=>x.VenueId).OnDelete(DeleteBehavior.Restrict);
            e.HasIndex(x=>new{x.UserId,x.Start});e.ToTable(t=>t.HasCheckConstraint("CK_Shift_Hours","[Hours] BETWEEN 1 AND 12"));});
    }
}


