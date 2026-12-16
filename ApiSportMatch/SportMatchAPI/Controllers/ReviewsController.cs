using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using System.Text.Json;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Identity;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed record SubmissionRequest(Guid RequestId, [Required, StringLength(64)] string Revision, [Required, StringLength(100, MinimumLength = 2)] string Representative, [StringLength(300)] string Note, bool Consent);
public sealed record ReviewDecision(Guid RequestId, [Required, StringLength(64)] string Revision, [Required, StringLength(64)] string VenueRevision, [Required] string Decision, [Required, StringLength(1000, MinimumLength = 5)] string Reason, [Required, StringLength(128)] string Password);
public sealed record AdminStatusRequest(Guid RequestId, [Required, StringLength(64)] string Revision, bool Active, [Required, StringLength(1000, MinimumLength = 5)] string Reason, [Required, StringLength(128)] string Password);

[ApiController, Route("api"), Authorize]
public sealed class ReviewsController(SportMatchDbContext db, IPasswordHasher<ApiUser> hasher) : ControllerBase
{
    Guid Actor => Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    static string Rev(byte[] b) => Convert.ToBase64String(b);
    IActionResult Changed() => Conflict(new { message = "Hồ sơ đã thay đổi. Tải lại trước khi thao tác." });
    async Task<bool> Password(string password, CancellationToken ct) { var u = await db.Users.AsNoTracking().SingleAsync(u => u.Id == Actor, ct); return u.Active && u.SecurityVersion == int.Parse(User.FindFirstValue("auth_version") ?? "0") && hasher.VerifyHashedPassword(u, u.PasswordHash, password) != PasswordVerificationResult.Failed; }
    async Task<object> View(VenueSubmission s, CancellationToken ct)
    {
        var v = await db.Venues.AsNoTracking().SingleAsync(v => v.Id == s.VenueId, ct);
        var files = await db.MediaFiles.AsNoTracking().Where(f => db.SubmissionFiles.Any(x => x.SubmissionId == s.Id && x.FileId == f.Id)).OrderBy(f => f.Kind).ThenBy(f => f.Id).Select(f => new { f.Id, f.Kind, f.FileName, f.ContentType, size = f.Bytes, revision = Convert.ToBase64String(f.Revision) }).ToArrayAsync(ct);
        return new { s.Id, s.VenueId, s.SubmittedBy, s.Representative, s.Note, s.State, s.SubmittedAt, s.ReviewedAt, s.ReviewedBy, s.ReviewNote, revision = Rev(s.Revision), venueRevision = Rev(v.Revision), v.HasPublished, v.AdminSuspended, profile = JsonSerializer.Deserialize<ReviewProfile>(s.SnapshotJson), files };
    }
    [HttpGet("owner/venues/{id}/submissions"), Authorize(Roles = "owner")]
    public async Task<IActionResult> History(string id, CancellationToken ct)
    {
        if (!await db.Venues.AnyAsync(v => v.Id == id && v.OwnerId == Actor, ct)) return NotFound();
        var rows = await db.VenueSubmissions.AsNoTracking().Where(x => x.VenueId == id).OrderByDescending(x => x.SubmittedAt).Take(20).ToListAsync(ct);
        var result = new List<object>(); foreach (var s in rows) result.Add(await View(s, ct)); return Ok(result);
    }
    [HttpPost("owner/venues/{id}/submission"), Authorize(Roles = "owner")]
    public async Task<IActionResult> Submit(string id, SubmissionRequest r, CancellationToken ct)
    {
        if (r.RequestId == Guid.Empty || !r.Consent || r.Representative.Trim().Length < 2) return BadRequest(new { message = "Nhập người đại diện và xác nhận thông tin hồ sơ." });
        await using var tx = await db.Database.BeginTransactionAsync(ct); await VenueWrites.LockAsync(db, id, ct);
        var v = await db.Venues.SingleOrDefaultAsync(v => v.Id == id && v.OwnerId == Actor, ct); if (v is null) return NotFound();
        var old = await db.VenueSubmissions.AsNoTracking().SingleOrDefaultAsync(s => s.Id == r.RequestId, ct);
        if (old is not null) { if (old.SubmittedBy != Actor || old.VenueId != id) return NotFound(); return old.Representative == r.Representative.Trim() && old.Note == r.Note.Trim() ? Ok(await View(old, ct)) : Changed(); }
        if (Rev(v.Revision) != r.Revision || v.ReviewState == "pending") return Changed();
        var files = await db.MediaFiles.Where(f => f.VenueId == id && f.DeletedAt == null).ToListAsync(ct);
        if (!files.Any(f => f.Kind == "venue_photo") || !files.Any(f => f.Kind == "legal_document") || !await db.Courts.AnyAsync(c => c.VenueId == id && c.Active, ct)) return BadRequest(new { message = "Cần ít nhất một ảnh sân, một giấy tờ pháp lý và một sân con đang mở." });
        var p = ReviewModels.Profile(v); if (await ReviewModels.HoursConflict(db, id, p, ct)) return Conflict(new { message = "Giờ đề xuất xung đột với lịch đặt, giờ khóa hoặc bảng giá hiện có." });
        var s = new VenueSubmission { Id = r.RequestId, VenueId = id, SubmittedBy = Actor, Representative = r.Representative.Trim(), Note = r.Note.Trim(), SnapshotJson = JsonSerializer.Serialize(p), SubmittedAt = DateTimeOffset.UtcNow };
        db.VenueSubmissions.Add(s); db.SubmissionFiles.AddRange(files.Select(f => new SubmissionFile { SubmissionId = s.Id, FileId = f.Id })); v.ReviewState = "pending"; v.ReviewNote = "";
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await View(s, ct));
    }
    [HttpPost("owner/venues/{id}/submission/{submissionId:guid}/withdraw"), Authorize(Roles = "owner")]
    public async Task<IActionResult> Withdraw(string id, Guid submissionId, MediaRevision r, CancellationToken ct)
    {
        await using var tx = await db.Database.BeginTransactionAsync(ct); await VenueWrites.LockAsync(db, id, ct);
        var v = await db.Venues.SingleOrDefaultAsync(v => v.Id == id && v.OwnerId == Actor, ct); if (v is null) return NotFound();
        var s = await db.VenueSubmissions.SingleOrDefaultAsync(x => x.Id == submissionId && x.VenueId == id, ct); if (s is null) return NotFound();
        if (s.State == "withdrawn") return Ok(await View(s, ct)); if (s.State != "pending" || Rev(s.Revision) != r.Revision) return Changed();
        s.State = "withdrawn"; s.ReviewedAt = DateTimeOffset.UtcNow; v.ReviewState = "draft"; await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await View(s, ct));
    }
    [HttpGet("admin/submissions"), Authorize(Roles = "admin")]
    public async Task<IActionResult> Queue([FromQuery] string state = "pending", [FromQuery] int page = 1, CancellationToken ct = default)
    {
        if (page < 1 || page > 10000) return BadRequest();
        var query = db.VenueSubmissions.AsNoTracking().Where(s => state == "all" || s.State == state);
        var total = await query.CountAsync(ct); var rows = await query.OrderByDescending(s => s.SubmittedAt).ThenBy(s => s.Id).Skip((page - 1) * 20).Take(20).ToListAsync(ct);
        var items = new List<object>(); foreach (var s in rows) items.Add(await View(s, ct)); return Ok(new { total, items });
    }
    [HttpGet("admin/submissions/{id:guid}"), Authorize(Roles = "admin")]
    public async Task<IActionResult> Detail(Guid id, CancellationToken ct) { var s = await db.VenueSubmissions.AsNoTracking().SingleOrDefaultAsync(s => s.Id == id, ct); return s is null ? NotFound() : Ok(await View(s, ct)); }
    [HttpPost("admin/submissions/{id:guid}/decision"), Authorize(Roles = "admin"), EnableRateLimiting("login")]
    public async Task<IActionResult> Decide(Guid id, ReviewDecision r, CancellationToken ct)
    {
        if (r.RequestId == Guid.Empty || !new[] { "approved", "supplement", "rejected" }.Contains(r.Decision) || r.Reason.Trim().Length < 5) return BadRequest();
        if (!await Password(r.Password, ct)) return BadRequest(new { message = "Mật khẩu xác nhận không đúng." });
        var hint = await db.VenueSubmissions.AsNoTracking().SingleOrDefaultAsync(s => s.Id == id, ct); if (hint is null) return NotFound();
        await using var tx = await db.Database.BeginTransactionAsync(ct); await VenueWrites.LockAsync(db, hint.VenueId, ct);
        var s = await db.VenueSubmissions.SingleAsync(x => x.Id == id, ct); var v = await db.Venues.SingleAsync(v => v.Id == s.VenueId, ct);
        if (s.DecisionId == r.RequestId) return s.ReviewedBy == Actor && s.State == r.Decision && s.ReviewNote == r.Reason.Trim() ? Ok(await View(s, ct)) : Changed();
        if (s.State != "pending" || Rev(s.Revision) != r.Revision || Rev(v.Revision) != r.VenueRevision) return Changed();
        if (r.Decision == "approved") { var p = JsonSerializer.Deserialize<ReviewProfile>(s.SnapshotJson)!; if (await ReviewModels.HoursConflict(db, v.Id, p, ct)) return Conflict(new { message = "Có lịch hoặc bảng giá mới ngoài giờ đề xuất. Yêu cầu chủ sân bổ sung hồ sơ." }); ReviewModels.Apply(v, p); v.HasPublished = true; v.DraftJson = null; }
        s.State = r.Decision; s.ReviewNote = r.Reason.Trim(); s.ReviewedAt = DateTimeOffset.UtcNow; s.ReviewedBy = Actor; s.DecisionId = r.RequestId; v.ReviewState = s.State; v.ReviewNote = s.ReviewNote;
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await View(s, ct));
    }
    [HttpGet("admin/venues"), Authorize(Roles = "admin")]
    public async Task<IActionResult> Venues([FromQuery] int page = 1, CancellationToken ct = default) { if (page < 1 || page > 10000) return BadRequest(); return Ok(new { total = await db.Venues.CountAsync(ct), items = await db.Venues.AsNoTracking().OrderBy(v => v.Name).ThenBy(v => v.Id).Skip((page - 1) * 20).Take(20).Select(v => new { v.Id, name = v.Name, v.Address, v.OwnerId, v.Active, v.HasPublished, v.AdminSuspended, v.ReviewState, v.ReviewNote, revision = Convert.ToBase64String(v.Revision) }).ToArrayAsync(ct) }); }
    [HttpGet("admin/users"), Authorize(Roles = "admin")]
    public async Task<IActionResult> Users([FromQuery] string role = "all", [FromQuery] int page = 1, CancellationToken ct = default) { if (page < 1 || page > 10000) return BadRequest(); var q = db.Users.AsNoTracking().Where(u => role == "all" || u.Role == role); return Ok(new { total = await q.CountAsync(ct), items = await q.OrderBy(u => u.DisplayName).ThenBy(u => u.Id).Skip((page - 1) * 20).Take(20).Select(u => new { u.Id, name = u.DisplayName, u.Identifier, u.Phone, u.Role, u.Active, revision = Convert.ToBase64String(u.Revision) }).ToArrayAsync(ct) }); }
    [HttpPost("admin/{kind}/{id}/status"), Authorize(Roles = "admin"), EnableRateLimiting("login")]
    public async Task<IActionResult> Status(string kind, string id, AdminStatusRequest r, CancellationToken ct)
    {
        if (r.RequestId == Guid.Empty || r.Reason.Trim().Length < 5 || !(kind == "venues" || kind == "users")) return BadRequest();
        if (!await Password(r.Password, ct)) return BadRequest(new { message = "Mật khẩu xác nhận không đúng." });
        await using var tx = await db.Database.BeginTransactionAsync(ct);
        if (kind == "venues") await VenueWrites.LockAsync(db, id, ct); else { if (!Guid.TryParse(id, out var uid)) return NotFound(); await StaffAccess.LockAsync(db, uid, ct); }
        await db.Database.ExecuteSqlInterpolatedAsync($"DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource={"SportMatch:admin-action:" + r.RequestId},@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000; IF @r<0 THROW 51001,'Action busy.',1;", ct);
        var old = await db.AdminActions.SingleOrDefaultAsync(a => a.Id == r.RequestId, ct); if (old is not null) return old.ActorId == Actor && old.Kind == kind && old.Target == id && old.Active == r.Active && old.Reason == r.Reason.Trim() ? Ok(new { saved = true }) : Changed();
        if (kind == "venues") { var v = await db.Venues.SingleOrDefaultAsync(v => v.Id == id, ct); if (v is null) return NotFound(); if (Rev(v.Revision) != r.Revision) return Changed(); v.AdminSuspended = !r.Active; v.ReviewNote = r.Reason.Trim(); }
        else { var u = await db.Users.SingleOrDefaultAsync(u => u.Id == Guid.Parse(id), ct); if (u is null) return NotFound(); if (u.Role == "admin" || u.Id == Actor) return BadRequest(new { message = "Không khóa tài khoản quản trị trong màn hình này." }); if (Rev(u.Revision) != r.Revision) return Changed(); if (u.Active != r.Active) { u.Active = r.Active; u.SecurityVersion++; } }
        db.AdminActions.Add(new AdminAction { Id = r.RequestId, ActorId = Actor, Kind = kind, Target = id, Active = r.Active, Reason = r.Reason.Trim(), CreatedAt = DateTimeOffset.UtcNow }); await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(new { saved = true });
    }
}
