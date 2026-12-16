using Microsoft.EntityFrameworkCore;
namespace SportMatchAPI.Data;

public sealed class ShiftChange
{
    public Guid Id { get; set; }
    public Guid ShiftId { get; set; }
    public Guid UserId { get; set; }
    public DateTimeOffset OriginalStart { get; set; }
    public int OriginalHours { get; set; }
    public required string ShiftRevision { get; set; }
    public DateTimeOffset ProposedStart { get; set; }
    public int ProposedHours { get; set; }
    public required string Reason { get; set; }
    public string State { get; set; } = "pending";
    public DateTimeOffset CreatedAt { get; set; }
    public DateTimeOffset? ReviewedAt { get; set; }
    public Guid? ReviewedBy { get; set; }
    public Guid? DecisionId { get; set; }
    public string ReviewNote { get; set; } = "";
    public byte[] Revision { get; set; } = [];
}
public static class ShiftWork
{
    public static string Rev(byte[] r) => Convert.ToBase64String(r);
    public static object View(StaffShift s, string venueName = "", bool employee = false)
    {
        var now = DateTimeOffset.UtcNow;
        return new
        {
            s.Id,
            s.UserId,
            s.VenueId,
            venueName,
            s.Start,
            s.Hours,
            s.Cancelled,
            s.Note,
            s.CheckedInAt,
            s.CheckedOutAt,
            state = s.Cancelled ? "cancelled" : s.CheckedOutAt != null ? "completed" : s.CheckedInAt != null ? "checked_in" : "scheduled",
            canClockIn = employee && !s.Cancelled && s.CheckedInAt == null && now >= s.Start.AddMinutes(-15) && now < s.Start.AddHours(s.Hours),
            canClockOut = employee && !s.Cancelled && s.CheckedInAt != null && s.CheckedOutAt == null && now >= s.Start.AddHours(s.Hours),
            lateMinutes = s.CheckedInAt is DateTimeOffset entered ? Math.Max(0, (int)(entered - s.Start).TotalMinutes) : 0,
            revision = Rev(s.Revision)
        };
    }
    public static void Configure(ModelBuilder model)
    {
        model.Entity<StaffShift>().ToTable(t => t.HasCheckConstraint("CK_Shift_Clock", "([CheckedInAt] IS NULL AND [CheckInRequestId] IS NULL AND [CheckedOutAt] IS NULL AND [CheckOutRequestId] IS NULL) OR ([CheckedInAt] IS NOT NULL AND [CheckInRequestId] IS NOT NULL AND [Cancelled]=0 AND (([CheckedOutAt] IS NULL AND [CheckOutRequestId] IS NULL) OR ([CheckedOutAt]>=[CheckedInAt] AND [CheckOutRequestId] IS NOT NULL)))"));
        model.Entity<ShiftChange>(e =>
        {
            e.HasKey(x => x.Id); e.Property(x => x.ShiftRevision).HasMaxLength(64); e.Property(x => x.Reason).HasMaxLength(300); e.Property(x => x.State).HasMaxLength(16); e.Property(x => x.ReviewNote).HasMaxLength(300); e.Property(x => x.Revision).IsRowVersion();
            e.HasOne<StaffShift>().WithMany().HasForeignKey(x => x.ShiftId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<StaffProfile>().WithMany().HasForeignKey(x => x.UserId).OnDelete(DeleteBehavior.Restrict);
            e.HasOne<ApiUser>().WithMany().HasForeignKey(x => x.ReviewedBy).OnDelete(DeleteBehavior.Restrict);
            e.HasIndex(x => x.ShiftId).IsUnique().HasFilter("[State]='pending'"); e.HasIndex(x => new { x.UserId, x.CreatedAt });
            e.ToTable(t => t.HasCheckConstraint("CK_ShiftChange_Values", "[State] IN ('pending','approved','rejected','withdrawn') AND [OriginalHours] BETWEEN 1 AND 12 AND [ProposedHours] BETWEEN 1 AND 12"));
        });
    }
    public static async Task<string?> Validate(SportMatchDbContext db, StaffShift s, DateTimeOffset start, int hours, CancellationToken ct)
    {
        var now = DateTimeOffset.UtcNow;
        if (s.Cancelled || s.CheckedInAt != null || s.Start <= now) return "Chỉ đổi ca tương lai chưa chấm công và chưa bị hủy.";
        if (start <= now || start > now.AddDays(90) || hours < 1 || hours > 12) return "Chọn ca tương lai 1–12 giờ trong 90 ngày tới.";
        var local = start.ToOffset(TimeSpan.FromHours(7));
        var venue = await db.Venues.AsNoTracking().SingleAsync(v => v.Id == s.VenueId, ct);
        if (!venue.Active || venue.AdminSuspended || !await StaffAccess.Venues(db, s.UserId, "schedule").ContainsAsync(s.VenueId, ct)) return "Nhân viên hoặc cơ sở không còn đủ điều kiện phân ca.";
        if (local.TimeOfDay.Ticks % TimeSpan.TicksPerHour != 0 || local.Hour < venue.OpenHour || local.Hour + hours > venue.CloseHour) return "Ca phải bắt đầu vào giờ tròn và nằm trong giờ mở cửa.";
        var end = start.AddHours(hours);
        if (await db.StaffShifts.AnyAsync(x => x.Id != s.Id && x.UserId == s.UserId && !x.Cancelled && x.Start < end && x.Start.AddHours(x.Hours) > start, ct)) return "Nhân viên đã có ca trùng giờ, kể cả ở cơ sở khác.";
        return null;
    }
}
