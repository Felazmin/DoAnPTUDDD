using System.Security.Claims;
using System.Text;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

[ApiController, Route("api/social")]
public sealed partial class SocialController(SportMatchDbContext db, IMediaStore storage) : ControllerBase
{
    Guid Actor => Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    bool Owner => User.IsInRole("owner"); bool Employee => User.IsInRole("employee"); bool Customer => User.IsInRole("customer");
    IQueryable<SocialOrder> Visible() => db.SocialOrders.Where(o => Customer ? o.CustomerId == Actor : Owner ? db.SocialEvents.Any(e => e.Id == o.EventId && db.Venues.Any(v => v.Id == e.VenueId && v.OwnerId == Actor)) : Employee && db.SocialEvents.Any(e => e.Id == o.EventId && StaffAccess.Venues(db, Actor, "schedule").Contains(e.VenueId)));
    async Task<bool> Can(string venue, string permission, CancellationToken ct) => Owner ? await db.Venues.AnyAsync(v => v.Id == venue && v.OwnerId == Actor, ct) : Employee && await StaffAccess.Venues(db, Actor, permission).ContainsAsync(venue, ct);
    async Task Lock(SocialEvent e, CancellationToken ct) { if (Employee) await StaffAccess.LockAsync(db, Actor, ct); await VenueWrites.LockAsync(db, e.VenueId, ct); await SocialRules.Lock(db, e.Id, ct); }
    IActionResult Changed(string message = "Dữ liệu đã thay đổi. Tải lại trước khi thao tác.") => Conflict(new { message });
    async Task<object> EventView(SocialEvent e, CancellationToken ct)
    {
        var v = await db.Venues.AsNoTracking().SingleAsync(v => v.Id == e.VenueId, ct); var now = DateTimeOffset.UtcNow;
        var used = await db.SocialOrders.Where(o => o.EventId == e.Id && o.CancelledAt == null && (o.PaymentState == "paid" || o.PaymentState == "pending" || o.Deadline > now)).SumAsync(o => o.Quantity, ct);
        var courts = await (from x in db.SocialCourts join c in db.Courts on x.CourtId equals c.Id where x.EventId == e.Id orderby c.Id select new { c.Id, c.Name }).ToArrayAsync(ct);
        var publicVenue = !await db.SocialCourts.AnyAsync(x => x.EventId == e.Id && db.Courts.Any(c => c.Id == x.CourtId && !c.Active), ct) && v.HasPublished && v.Active && !v.AdminSuspended && await db.Users.AnyAsync(u => u.Id == v.OwnerId && u.Active, ct);
        return new { e.Id, e.VenueId, e.Title, e.Description, e.Start, end = SocialRules.End(e), e.Minutes, e.Capacity, e.Price, e.Active, e.CancelledAt, e.CancelReason, remaining = Math.Max(0, e.Capacity - used), reserved = used, hasOrders = await db.SocialOrders.AnyAsync(o => o.EventId == e.Id, ct), venueName = v.Name, venueAddress = v.Address, v.Sport, v.CoverFileId, courts, canBuy = publicVenue && e.Active && e.CancelledAt == null && SocialRules.End(e) > now && used < e.Capacity, revision = SocialRules.Rev(e.Revision), serverNow = now };
    }
    async Task<object> OrderView(SocialOrder o, CancellationToken ct)
    {
        var e = await db.SocialEvents.AsNoTracking().SingleAsync(e => e.Id == o.EventId, ct); var now = DateTimeOffset.UtcNow; var expired = SocialRules.Expired(o, now); var cancelled = o.CancelledAt != null || expired;
        var onsite = await Can(e.VenueId, "onsite", ct); var attendance = await Can(e.VenueId, "attendance", ct); var refund = await Can(e.VenueId, "refund", ct);
        var proofFiles = Customer || onsite ? await db.SocialProofs.Where(f => f.OrderId == o.Id && (Customer || f.SubmittedAt != null)).OrderByDescending(f => f.CreatedAt).Select(f => new { f.Id, f.FileName, f.ContentType, f.Size, f.SubmittedAt }).ToArrayAsync(ct) : [];
        var audit = await db.SocialActions.Where(a => a.OrderId == o.Id).OrderByDescending(a => a.CreatedAt).Take(20).Select(a => new { a.Kind, a.Note, a.CreatedAt }).ToArrayAsync(ct);
        var qr = o.PaidAt != null && !cancelled && o.CancellationState != "requested" && now < o.Start.AddMinutes(o.Minutes) ? $"SM-SOC:{o.Id}:{o.QrSecret}" : null;
        return new
        {
            o.Id,
            o.EventId,
            venueId = e.VenueId,
            o.CustomerId,
            o.EventTitle,
            o.VenueName,
            o.VenueAddress,
            o.Start,
            o.Minutes,
            o.Quantity,
            o.UnitPrice,
            o.Total,
            o.ContactName,
            o.ContactPhone,
            o.Note,
            o.CreatedAt,
            o.Deadline,
            o.PaymentState,
            o.DraftProofId,
            o.CurrentProofId,
            o.PaidAt,
            o.CheckedInAt,
            o.CancellationState,
            o.CancelReason,
            o.ReviewNote,
            o.RefundAmount,
            o.RefundedAt,
            o.RefundMethod,
            o.RefundReference,
            cancelled,
            eventEnded = o.Start.AddMinutes(o.Minutes) <= now && o.CheckedInAt == null && o.CancelledAt == null,
            expired = expired || o.CancellationState == "expired",
            qr,
            proofFiles,
            audit,
            revision = SocialRules.Rev(o.Revision),
            serverNow = now,
            canUpload = Customer && !cancelled && o.CancellationState != "requested" && (o.PaymentState == "awaiting_proof" || o.PaymentState == "rejected") && now < o.Deadline,
            canRequestCancellation = Customer && !cancelled && o.CheckedInAt == null && o.CancellationState != "requested" && now <= o.Start.AddHours(-24),
            canReviewPayment = onsite && o.PaymentState == "pending",
            canReviewCancellation = Owner && !cancelled && o.CancellationState == "requested",
            canRefund = refund && cancelled && o.PaidAt != null && o.RefundAmount > 0 && o.RefundedAt == null,
            canCheckIn = attendance && !cancelled && o.PaidAt != null && o.CheckedInAt == null && o.CancellationState != "requested" && now >= o.Start.AddMinutes(-15) && now < o.Start.AddMinutes(o.Minutes)
        };
    }
    [HttpGet("orders"), Authorize(Roles = "customer,owner,employee")]
    public async Task<IActionResult> Orders([FromQuery] int page = 1, [FromQuery] string state = "all", CancellationToken ct = default) { if (page < 1 || page > 10000 || !new[] { "all", "pending", "attended", "expired", "cancelled" }.Contains(state)) return BadRequest(); var now = DateTimeOffset.UtcNow; var q = Visible().AsNoTracking(); q = state switch { "pending" => q.Where(o => o.PaymentState == "pending"), "attended" => q.Where(o => o.CheckedInAt != null), "cancelled" => q.Where(o => o.CancelledAt != null && o.CancellationState != "expired"), "expired" => q.Where(o => o.CancellationState == "expired" || o.CancelledAt == null && o.CheckedInAt == null && (o.Start.AddMinutes(o.Minutes) <= now || (o.PaymentState == "awaiting_proof" || o.PaymentState == "rejected") && o.Deadline <= now)), _ => q }; var total = await q.CountAsync(ct); var orders = await q.OrderByDescending(o => o.CreatedAt).ThenBy(o => o.Id).Skip((page - 1) * 20).Take(20).ToListAsync(ct); var items = new List<object>(); foreach (var o in orders) items.Add(await OrderView(o, ct)); return Ok(new { total, items }); }
    [HttpGet("orders/{id:guid}"), Authorize(Roles = "customer,owner,employee")]
    public async Task<IActionResult> Order(Guid id, CancellationToken ct) { var hint = await Visible().AsNoTracking().SingleOrDefaultAsync(o => o.Id == id, ct); if (hint is null) return NotFound(); var e = await db.SocialEvents.AsNoTracking().SingleAsync(e => e.Id == hint.EventId, ct); await using var tx = await db.Database.BeginTransactionAsync(ct); await Lock(e, ct); await SocialRules.Expire(db, e.Id, ct); await tx.CommitAsync(ct); db.ChangeTracker.Clear(); var o = await Visible().AsNoTracking().SingleOrDefaultAsync(o => o.Id == id, ct); return o is null ? NotFound() : Ok(await OrderView(o, ct)); }
}
