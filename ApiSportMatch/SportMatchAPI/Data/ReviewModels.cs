using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public sealed record ReviewProfile(string Name, string Address, string Sport, string Phone, int OpenHour, int CloseHour);
public sealed class VenueSubmission
{
    public Guid Id { get; set; }
    public required string VenueId { get; set; }
    public Guid SubmittedBy { get; set; }
    public required string SnapshotJson { get; set; }
    public required string Representative { get; set; }
    public string Note { get; set; } = "";
    public string State { get; set; } = "pending";
    public DateTimeOffset SubmittedAt { get; set; }
    public DateTimeOffset? ReviewedAt { get; set; }
    public Guid? ReviewedBy { get; set; }
    public Guid? DecisionId { get; set; }
    public string ReviewNote { get; set; } = "";
    public byte[] Revision { get; set; } = [];
}
public sealed class SubmissionFile { public Guid SubmissionId { get; set; } public Guid FileId { get; set; } }
public sealed class AdminAction
{
    public Guid Id { get; set; }
    public Guid ActorId { get; set; }
    public required string Kind { get; set; }
    public required string Target { get; set; }
    public bool Active { get; set; }
    public required string Reason { get; set; }
    public DateTimeOffset CreatedAt { get; set; }
}
public static class ReviewModels
{
    public static void Apply(Venue v, ReviewProfile p) { v.Name = p.Name; v.Address = p.Address; v.Sport = p.Sport; v.Phone = p.Phone; v.OpenHour = p.OpenHour; v.CloseHour = p.CloseHour; }
    public static ReviewProfile Profile(Venue v) => v.DraftJson is null ? new(v.Name, v.Address, v.Sport, v.Phone, v.OpenHour, v.CloseHour) : System.Text.Json.JsonSerializer.Deserialize<ReviewProfile>(v.DraftJson)!;
    public static void Configure(ModelBuilder m)
    {
        m.Entity<Venue>(e =>
        {
            e.Property(v => v.ReviewState).HasMaxLength(16); e.Property(v => v.ReviewNote).HasMaxLength(1000); e.Property(v => v.DraftJson).HasMaxLength(4000);
            e.ToTable(t => t.HasCheckConstraint("CK_Venue_Review", "[ReviewState] IN ('draft','pending','approved','supplement','rejected')"));
        });
        m.Entity<VenueSubmission>(e =>
        {
            e.HasKey(x => x.Id); e.Property(x => x.VenueId).HasMaxLength(80); e.Property(x => x.Representative).HasMaxLength(100); e.Property(x => x.Note).HasMaxLength(300); e.Property(x => x.ReviewNote).HasMaxLength(1000); e.Property(x => x.State).HasMaxLength(16); e.Property(x => x.Revision).IsRowVersion();
            e.HasIndex(x => x.VenueId).IsUnique().HasFilter("[State]='pending'");
            e.HasOne<Venue>().WithMany().HasForeignKey(x => x.VenueId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.SubmittedBy).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.ReviewedBy).OnDelete(DeleteBehavior.Restrict);
            e.ToTable(t => t.HasCheckConstraint("CK_Submission_State", "[State] IN ('pending','withdrawn','approved','supplement','rejected')"));
        });
        m.Entity<SubmissionFile>(e => { e.HasKey(x => new { x.SubmissionId, x.FileId }); e.HasOne<VenueSubmission>().WithMany().HasForeignKey(x => x.SubmissionId).OnDelete(DeleteBehavior.Restrict); e.HasOne<MediaFile>().WithMany().HasForeignKey(x => x.FileId).OnDelete(DeleteBehavior.Restrict); });
        m.Entity<AdminAction>(e => { e.HasKey(x => x.Id); e.Property(x => x.Kind).HasMaxLength(20); e.Property(x => x.Target).HasMaxLength(80); e.Property(x => x.Reason).HasMaxLength(1000); e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.ActorId).OnDelete(DeleteBehavior.Restrict); });
    }
    public static async Task<bool> HoursConflict(SportMatchDbContext db, string id, ReviewProfile p, CancellationToken ct)
    {
        var today = DateOnly.FromDateTime(DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).DateTime);
        var ids = db.Courts.Where(c => c.VenueId == id).Select(c => c.Id);
        return await db.Bookings.AnyAsync(b => ids.Contains(b.CourtId) && b.CancelledAt == null && b.Date >= today && (b.StartHour < p.OpenHour || b.StartHour + b.Hours > p.CloseHour), ct)
         || await db.CourtBlocks.AnyAsync(b => ids.Contains(b.CourtId) && b.Date >= today && (b.StartHour < p.OpenHour || b.StartHour + b.Hours > p.CloseHour), ct)
         || await db.PriceBands.AnyAsync(b => ids.Contains(b.CourtId) && b.ToDate >= today && (b.FromHour < p.OpenHour || b.ToHour > p.CloseHour), ct);
    }
}
