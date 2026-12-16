using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed record ShiftChangeRequest(Guid RequestId, [Required, StringLength(64)] string Revision, DateTimeOffset Start, [Range(1, 12)] int Hours, [Required, StringLength(300, MinimumLength = 5)] string Reason);
public sealed record ShiftChangeDecision(Guid RequestId, [Required, StringLength(64)] string Revision, bool Approve, [Required, StringLength(300, MinimumLength = 5)] string Note);
public sealed record ShiftClockRequest(Guid RequestId, [Required, StringLength(64)] string Revision);

[ApiController, Route("api/staff"), Authorize(Roles = "owner,employee")]
public sealed class ShiftWorkController(SportMatchDbContext db) : ControllerBase
{
    Guid Actor => Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    bool Owner => User.IsInRole("owner");
    IQueryable<StaffShift> Visible() => db.StaffShifts.Where(s => Owner ? db.StaffProfiles.Any(p => p.UserId == s.UserId && p.OwnerId == Actor) : s.UserId == Actor && StaffAccess.Venues(db, Actor, "schedule").Contains(s.VenueId));
    IActionResult Changed() => Conflict(new { message = "Ca hoặc yêu cầu đã thay đổi. Tải lại trước khi thao tác." });
    async Task<object> View(ShiftChange r, CancellationToken ct)
    {
        var s = await db.StaffShifts.AsNoTracking().SingleAsync(s => s.Id == r.ShiftId, ct);
        return new { r.Id, r.ShiftId, r.UserId, r.OriginalStart, r.OriginalHours, r.ProposedStart, r.ProposedHours, r.Reason, r.State, r.CreatedAt, r.ReviewedAt, r.ReviewedBy, r.ReviewNote, revision = ShiftWork.Rev(r.Revision), venueId = s.VenueId, venueName = await db.Venues.Where(v => v.Id == s.VenueId).Select(v => v.Name).SingleAsync(ct), employeeName = await db.Users.Where(u => u.Id == s.UserId).Select(u => u.DisplayName).SingleAsync(ct) };
    }
    [HttpGet("shift-changes")]
    public async Task<IActionResult> List([FromQuery] string state = "all", [FromQuery] int page = 1, CancellationToken ct = default)
    {
        if (page < 1 || page > 10000 || !new[] { "all", "pending", "approved", "rejected", "withdrawn" }.Contains(state)) return BadRequest();
        var ids = Visible().Select(s => s.Id); var q = db.ShiftChanges.AsNoTracking().Where(r => ids.Contains(r.ShiftId) && (state == "all" || r.State == state)); var total = await q.CountAsync(ct);
        var rows = await q.OrderByDescending(r => r.CreatedAt).ThenBy(r => r.Id).Skip((page - 1) * 20).Take(20).ToListAsync(ct); var items = new List<object>(); foreach (var r in rows) items.Add(await View(r, ct)); return Ok(new { total, items });
    }
    [HttpPost("shifts/{id:guid}/change"), Authorize(Roles = "employee")]
    public async Task<IActionResult> RequestChange(Guid id, ShiftChangeRequest r, CancellationToken ct)
    {
        if (r.RequestId == Guid.Empty || r.Reason.Trim().Length < 5) return BadRequest(new { message = "Nhập lý do đổi ca ít nhất 5 ký tự." });
        await using var tx = await db.Database.BeginTransactionAsync(ct); await StaffAccess.LockAsync(db, Actor, ct);
        var s = await Visible().SingleOrDefaultAsync(s => s.Id == id, ct); if (s is null) return NotFound();
        var old = await db.ShiftChanges.AsNoTracking().SingleOrDefaultAsync(x => x.Id == r.RequestId, ct);
        if (old is not null) { if (old.UserId != Actor || old.ShiftId != id) return NotFound(); return old.ProposedStart == r.Start && old.ProposedHours == r.Hours && old.Reason == r.Reason.Trim() ? Ok(await View(old, ct)) : Changed(); }
        await VenueWrites.LockAsync(db, s.VenueId, ct);
        if (ShiftWork.Rev(s.Revision) != r.Revision) return Changed();
        if (s.Start == r.Start && s.Hours == r.Hours) return BadRequest(new { message = "Khung giờ đề xuất phải khác ca hiện tại." });
        if (await db.ShiftChanges.AnyAsync(x => x.ShiftId == id && x.State == "pending", ct)) return Conflict(new { message = "Ca đã có yêu cầu chờ duyệt. Rút yêu cầu trước khi gửi lại." });
        if (await ShiftWork.Validate(db, s, r.Start, r.Hours, ct) is string error) return Conflict(new { message = error });
        var row = new ShiftChange { Id = r.RequestId, ShiftId = id, UserId = Actor, OriginalStart = s.Start, OriginalHours = s.Hours, ShiftRevision = ShiftWork.Rev(s.Revision), ProposedStart = r.Start, ProposedHours = r.Hours, Reason = r.Reason.Trim(), CreatedAt = DateTimeOffset.UtcNow }; db.ShiftChanges.Add(row); await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await View(row, ct));
    }
    [HttpPost("shift-changes/{id:guid}/withdraw"), Authorize(Roles = "employee")]
    public async Task<IActionResult> Withdraw(Guid id, ShiftClockRequest r, CancellationToken ct)
    {
        if (r.RequestId == Guid.Empty) return BadRequest(); await using var tx = await db.Database.BeginTransactionAsync(ct); await StaffAccess.LockAsync(db, Actor, ct);
        var row = await db.ShiftChanges.SingleOrDefaultAsync(x => x.Id == id && x.UserId == Actor && Visible().Any(s => s.Id == x.ShiftId), ct); if (row is null) return NotFound();
        if (row.State == "withdrawn" && row.DecisionId == r.RequestId) return Ok(await View(row, ct));
        if (row.State != "pending" || ShiftWork.Rev(row.Revision) != r.Revision) return Changed(); row.State = "withdrawn"; row.ReviewedAt = DateTimeOffset.UtcNow; row.ReviewedBy = Actor; row.DecisionId = r.RequestId; row.ReviewNote = "Nhân viên rút yêu cầu."; await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await View(row, ct));
    }
    [HttpPost("shift-changes/{id:guid}/decision"), Authorize(Roles = "owner")]
    public async Task<IActionResult> Decide(Guid id, ShiftChangeDecision r, CancellationToken ct)
    {
        if (r.RequestId == Guid.Empty || r.Note.Trim().Length < 5) return BadRequest(new { message = "Nhập nhận xét ít nhất 5 ký tự." });
        var hint = await db.ShiftChanges.AsNoTracking().SingleOrDefaultAsync(x => x.Id == id && Visible().Any(s => s.Id == x.ShiftId), ct); if (hint is null) return NotFound();
        await using var tx = await db.Database.BeginTransactionAsync(ct); await StaffAccess.LockAsync(db, hint.UserId, ct);
        var row = await db.ShiftChanges.SingleAsync(x => x.Id == id, ct); var s = await Visible().SingleAsync(s => s.Id == row.ShiftId, ct);
        var state = r.Approve ? "approved" : "rejected";
        if (row.DecisionId == r.RequestId) return row.ReviewedBy == Actor && row.State == state && row.ReviewNote == r.Note.Trim() ? Ok(await View(row, ct)) : Changed();
        if (row.State != "pending" || ShiftWork.Rev(row.Revision) != r.Revision) return Changed();
        if (r.Approve) { await VenueWrites.LockAsync(db, s.VenueId, ct); if (ShiftWork.Rev(s.Revision) != row.ShiftRevision) return Changed(); if (await ShiftWork.Validate(db, s, row.ProposedStart, row.ProposedHours, ct) is string error) return Conflict(new { message = error }); s.Start = row.ProposedStart; s.Hours = row.ProposedHours; }
        row.State = state; row.DecisionId = r.RequestId; row.ReviewedBy = Actor; row.ReviewedAt = DateTimeOffset.UtcNow; row.ReviewNote = r.Note.Trim(); await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await View(row, ct));
    }
    [HttpPost("shifts/{id:guid}/clock/{operation}"), Authorize(Roles = "employee")]
    public async Task<IActionResult> Clock(Guid id, string operation, ShiftClockRequest r, CancellationToken ct)
    {
        if (r.RequestId == Guid.Empty || !(operation == "in" || operation == "out")) return BadRequest();
        await using var tx = await db.Database.BeginTransactionAsync(ct); await StaffAccess.LockAsync(db, Actor, ct);
        var s = await Visible().SingleOrDefaultAsync(s => s.Id == id, ct); if (s is null) return NotFound();
        if ((operation == "in" ? s.CheckInRequestId : s.CheckOutRequestId) == r.RequestId) return Ok(ShiftWork.View(s, employee: true));
        if (s.Cancelled || ShiftWork.Rev(s.Revision) != r.Revision) return Changed(); var now = DateTimeOffset.UtcNow;
        if (operation == "in")
        {
            if (s.CheckedInAt != null || now < s.Start.AddMinutes(-15) || now >= s.Start.AddHours(s.Hours)) return Conflict(new { message = "Chỉ vào ca từ 15 phút trước giờ bắt đầu đến trước khi ca kết thúc." }); s.CheckedInAt = now; s.CheckInRequestId = r.RequestId;
            foreach (var row in await db.ShiftChanges.Where(x => x.ShiftId == id && x.State == "pending").ToListAsync(ct)) { row.State = "withdrawn"; row.ReviewedBy = Actor; row.ReviewedAt = now; row.ReviewNote = "Ca đã chấm công vào, không còn đổi ca."; }
        }
        else { if (s.CheckedInAt == null || s.CheckedOutAt != null || now < s.Start.AddHours(s.Hours)) return Conflict(new { message = "Cần vào ca trước và chỉ ra ca sau giờ kết thúc." }); s.CheckedOutAt = now; s.CheckOutRequestId = r.RequestId; }
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(ShiftWork.View(s, employee: true));
    }
}
