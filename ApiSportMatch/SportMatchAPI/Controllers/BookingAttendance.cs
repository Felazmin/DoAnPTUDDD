using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Contracts;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed partial class BookingsController
{
    [HttpPost("{id:guid}/attendance"), Authorize(Roles = "owner,employee")]
    public async Task<IActionResult> Attendance(Guid id, AttendanceRequest input, CancellationToken ct)
    {
        var venue = await BookingVenue(id, ct); if (venue is null) return NotFound();
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        if (IsEmployee) await StaffAccess.LockAsync(db, Actor, ct);
        await VenueWrites.LockAsync(db, venue, ct);
        if (IsEmployee && !await StaffAccess.Venues(db, Actor, "attendance").ContainsAsync(venue, ct)) return Forbid();
        var b = await Visible().SingleOrDefaultAsync(b => b.Id == id, ct); if (b is null) return NotFound();
        var now = DateTimeOffset.UtcNow; var start = Start(b); var end = start.AddHours(b.Hours);
        if (b.Revision is null || Convert.ToBase64String(b.Revision) != input.Revision || b.CancelledAt != null || b.CancellationState == "requested") return Changed();
        var valid = input.State switch
        {
            "checked_in" => b.Attendance == "pending" && b.PaidAt != null && now >= start.AddMinutes(-30) && now < end,
            "completed" => b.Attendance == "checked_in" && now >= end,
            "absent" => b.Attendance == "pending" && now >= end,
            _ => false
        };
        if (!valid) return Conflict(new { message = "Chưa đủ điều kiện điểm danh. Nhận sân từ 30 phút trước giờ chơi sau khi thu tiền; hoàn tất hoặc vắng mặt sau giờ kết thúc." });
        b.Attendance = input.State; b.AttendanceBy = Actor; b.AttendanceAt = now;
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await View(b, ct));
    }
}
