using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed record SocialEventRequest(Guid RequestId, [Required, StringLength(80)] string VenueId, [Required, StringLength(150, MinimumLength = 3)] string Title, [Required, StringLength(2000, MinimumLength = 10)] string Description, DateTimeOffset Start, [Range(30, 240)] int Minutes, [Range(2, 500)] int Capacity, [Range(10000, 1000000)] int Price, bool Active, [Required, MinLength(1), MaxLength(20)] int[] CourtIds, string? Revision = null);
public sealed partial class SocialController
{
    [HttpGet("events"), AllowAnonymous]
    public async Task<IActionResult> Events(string? venue, DateOnly? from, DateOnly? to, CancellationToken ct)
    {
        var now = DateTimeOffset.UtcNow; var first = from ?? DateOnly.FromDateTime(now.ToOffset(TimeSpan.FromHours(7)).DateTime); if (first.Year < 2020 || first.Year > 2100) return BadRequest(); var last = to ?? first.AddDays(6); if (last < first || last.DayNumber - first.DayNumber > 30 || last.Year > 2100) return BadRequest(); var begin = new DateTimeOffset(first.ToDateTime(TimeOnly.MinValue), TimeSpan.FromHours(7)); var end = new DateTimeOffset(last.AddDays(1).ToDateTime(TimeOnly.MinValue), TimeSpan.FromHours(7));
        var rows = await db.SocialEvents.AsNoTracking().Where(e => e.Active && e.CancelledAt == null && (venue == null || e.VenueId == venue) && e.Start >= begin && e.Start < end && db.Venues.Any(v => v.Id == e.VenueId && v.HasPublished && v.Active && !v.AdminSuspended && db.Users.Any(u => u.Id == v.OwnerId && u.Active))).OrderBy(e => e.Start).ThenBy(e => e.Id).Take(201).ToListAsync(ct); if (rows.Count > 200) return BadRequest(new { message = "Chọn khoảng ngày ngắn hơn." }); var items = new List<object>(); foreach (var e in rows) items.Add(await EventView(e, ct)); return Ok(items);
    }
    [HttpGet("manage/events"), Authorize(Roles = "owner,employee")]
    public async Task<IActionResult> ManageEvents(int page = 1, CancellationToken ct = default) { if (page < 1 || page > 10000) return BadRequest(); var venues = Owner ? db.Venues.Where(v => v.OwnerId == Actor).Select(v => v.Id) : StaffAccess.Venues(db, Actor, "schedule"); var q = db.SocialEvents.AsNoTracking().Where(e => venues.Contains(e.VenueId)); var total = await q.CountAsync(ct); var rows = await q.OrderByDescending(e => e.Start).ThenBy(e => e.Id).Skip((page - 1) * 20).Take(20).ToListAsync(ct); var items = new List<object>(); foreach (var e in rows) items.Add(await EventView(e, ct)); return Ok(new { total, items }); }
    [HttpGet("events/{id:guid}"), AllowAnonymous]
    public async Task<IActionResult> Event(Guid id, CancellationToken ct) { var e = await db.SocialEvents.AsNoTracking().SingleOrDefaultAsync(e => e.Id == id, ct); if (e is null) return NotFound(); var published = await db.Venues.AnyAsync(v => v.Id == e.VenueId && v.HasPublished && v.Active && !v.AdminSuspended && db.Users.Any(u => u.Id == v.OwnerId && u.Active), ct); if (!(published && e.Active && e.CancelledAt == null) && !await Can(e.VenueId, "schedule", ct)) return NotFound(); return Ok(await EventView(e, ct)); }
    async Task ReleaseBlocks(SocialEvent e, CancellationToken ct) { var links = await db.SocialCourts.Where(x => x.EventId == e.Id).ToListAsync(ct); var ids = links.Where(x => x.BlockId != null).Select(x => x.BlockId!.Value).ToArray(); foreach (var x in links) x.BlockId = null; await db.SaveChangesAsync(ct); db.CourtBlocks.RemoveRange(await db.CourtBlocks.Where(b => ids.Contains(b.Id)).ToListAsync(ct)); await db.SaveChangesAsync(ct); }
    async Task<bool> Allocate(SocialEvent e, int[] courtIds, CancellationToken ct)
    {
        var local = e.Start.ToOffset(TimeSpan.FromHours(7)); var date = DateOnly.FromDateTime(local.DateTime); var first = local.Hour; var end = (int)Math.Ceiling((local.TimeOfDay.TotalMinutes + e.Minutes) / 60);
        if (await db.BookingSlots.AnyAsync(s => courtIds.Contains(s.CourtId) && s.Date == date && s.Hour >= first && s.Hour < end, ct) || await db.CourtBlocks.AnyAsync(b => courtIds.Contains(b.CourtId) && b.Date == date && b.StartHour < end && b.StartHour + b.Hours > first, ct)) return false;
        foreach (var id in courtIds) { var block = new CourtBlock { Id = Guid.NewGuid(), CourtId = id, Date = date, StartHour = first, Hours = end - first, Reason = "Social: " + e.Title }; db.CourtBlocks.Add(block); db.SocialCourts.Add(new SocialCourt { EventId = e.Id, CourtId = id, BlockId = block.Id }); }
        return true;
    }
    [HttpPost("events"), Authorize(Roles = "owner")]
    public Task<IActionResult> CreateEvent(SocialEventRequest r, CancellationToken ct) => SaveEvent(r.RequestId, r, true, ct);
    [HttpPut("events/{id:guid}"), Authorize(Roles = "owner")]
    public Task<IActionResult> UpdateEvent(Guid id, SocialEventRequest r, CancellationToken ct) => SaveEvent(id, r, false, ct);
    async Task<IActionResult> SaveEvent(Guid id, SocialEventRequest r, bool create, CancellationToken ct)
    {
        if (r.Start.Year < 2020 || r.Start.Year > 2100 || id == Guid.Empty || r.Title.Trim().Length < 3 || r.Description.Trim().Length < 10 || r.Minutes % 30 != 0 || r.Price % 1000 != 0 || r.CourtIds.Distinct().Count() != r.CourtIds.Length) return BadRequest(new { message = "Kiểm tra tên, mô tả, sân con, thời lượng và giá." });
        await using var tx = await db.Database.BeginTransactionAsync(ct); await VenueWrites.LockAsync(db, r.VenueId, ct); await SocialRules.Lock(db, id, ct);
        var v = await db.Venues.SingleOrDefaultAsync(v => v.Id == r.VenueId && v.OwnerId == Actor, ct); if (v is null) return NotFound();
        var hash = SocialRules.Hash(new { r.VenueId, title = r.Title.Trim(), description = r.Description.Trim(), r.Start, r.Minutes, r.Capacity, r.Price, r.Active, courts = r.CourtIds.Order().ToArray() });
        var e = await db.SocialEvents.SingleOrDefaultAsync(e => e.Id == id, ct);
        if (create && e is not null) return e.VenueId == r.VenueId && e.CreateHash == hash ? Ok(await EventView(e, ct)) : Changed();
        if (!create && (e is null || e.VenueId != r.VenueId)) return NotFound();
        if (e?.CancelledAt != null) return Changed("Sự kiện đã hủy không thể khôi phục.");
        if (!create && SocialRules.Rev(e!.Revision) != r.Revision) return Changed();
        if (r.Active && (!v.HasPublished || !v.Active || v.AdminSuspended)) return BadRequest(new { message = "Cơ sở cần được duyệt, mở nhận đặt và không bị admin khóa." });
        if (await db.Courts.CountAsync(c => r.CourtIds.Contains(c.Id) && c.VenueId == v.Id && c.Active, ct) != r.CourtIds.Length) return BadRequest(new { message = "Chọn sân con đang mở thuộc cơ sở của bạn." });
        var oldCourts = create ? [] : await db.SocialCourts.Where(x => x.EventId == id).Select(x => x.CourtId).ToArrayAsync(ct); var frame = create || e!.Start != r.Start || e.Minutes != r.Minutes || !oldCourts.Order().SequenceEqual(r.CourtIds.Order());
        if (!create) { await SocialRules.Expire(db, id, ct); if (await db.SocialOrders.AnyAsync(o => o.EventId == id, ct) && (frame || e!.Price != r.Price)) return Changed("Đã có đơn vé; giữ nguyên giờ, giá và sân con. Tạo sự kiện mới nếu cần đổi."); if (await db.SocialOrders.Where(o => o.EventId == id && o.CancelledAt == null).SumAsync(o => o.Quantity, ct) > r.Capacity) return Changed("Sức chứa không được thấp hơn số vé đang giữ chỗ/đã bán."); }
        var local = r.Start.ToOffset(TimeSpan.FromHours(7)); if (local.TimeOfDay.Ticks % (TimeSpan.TicksPerMinute * 30) != 0 || local.Hour * 60 + local.Minute < v.OpenHour * 60 || local.Hour * 60 + local.Minute + r.Minutes > v.CloseHour * 60 || frame && (r.Start <= DateTimeOffset.UtcNow || r.Start > DateTimeOffset.UtcNow.AddDays(90))) return BadRequest(new { message = "Chọn giờ tròn/nửa giờ, trong giờ mở cửa và 90 ngày tới." });
        if (create) { e = new SocialEvent { Id = id, VenueId = v.Id, Title = "", Description = "", CreateHash = hash, CreatedAt = DateTimeOffset.UtcNow }; db.SocialEvents.Add(e); } else if (frame) { await ReleaseBlocks(e!, ct); db.SocialCourts.RemoveRange(await db.SocialCourts.Where(x => x.EventId == id).ToListAsync(ct)); await db.SaveChangesAsync(ct); }
        e!.Title = r.Title.Trim(); e.Description = r.Description.Trim(); e.Start = r.Start; e.Minutes = r.Minutes; e.Capacity = r.Capacity; e.Price = r.Price; e.Active = r.Active;
        if (frame && !await Allocate(e, r.CourtIds, ct)) return Changed("Khung giờ đã có lịch đặt, giờ khóa hoặc sự kiện khác. Không ghi đè lịch sân.");
        await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await EventView(e, ct));
    }
    [HttpPost("events/{id:guid}/cancel"), Authorize(Roles = "owner")]
    public async Task<IActionResult> CancelEvent(Guid id, SocialTicketAction r, CancellationToken ct)
    {
        if (r.RequestId == Guid.Empty || r.Note.Trim().Length < 5) return BadRequest(); var hint = await db.SocialEvents.AsNoTracking().SingleOrDefaultAsync(e => e.Id == id && db.Venues.Any(v => v.Id == e.VenueId && v.OwnerId == Actor), ct); if (hint is null) return NotFound(); await using var tx = await db.Database.BeginTransactionAsync(ct); await Lock(hint, ct); var e = await db.SocialEvents.SingleAsync(e => e.Id == id, ct);
        if (e.CancellationRequestId == r.RequestId) return e.CancelReason == r.Note.Trim() ? Ok(await EventView(e, ct)) : Changed(); if (e.CancelledAt != null || SocialRules.Rev(e.Revision) != r.Revision || e.Start <= DateTimeOffset.UtcNow || await db.SocialOrders.AnyAsync(o => o.EventId == id && o.CheckedInAt != null, ct)) return Changed("Chỉ hủy toàn bộ sự kiện tương lai chưa có khách check-in.");
        await SocialRules.Expire(db, id, ct); e.CancelledAt = DateTimeOffset.UtcNow; e.CancellationRequestId = r.RequestId; e.CancelReason = r.Note.Trim(); e.Active = false;
        foreach (var o in await db.SocialOrders.Where(o => o.EventId == id && o.CancelledAt == null).ToListAsync(ct)) { o.CancelledAt = e.CancelledAt; o.CancellationState = "approved"; o.CancelReason = "Ban tổ chức hủy sự kiện: " + r.Note.Trim(); if (o.CancelReason.Length > 300) o.CancelReason = o.CancelReason[..300]; o.RefundAmount = o.PaidAt is null ? 0 : o.Total; db.SocialActions.Add(new SocialAction { Id = Guid.NewGuid(), OrderId = o.Id, ActorId = Actor, Kind = "event_cancelled", Hash = "", Note = r.Note.Trim(), CreatedAt = e.CancelledAt.Value }); }
        await ReleaseBlocks(e, ct); await db.SaveChangesAsync(ct); await tx.CommitAsync(ct); return Ok(await EventView(e, ct));
    }
}
