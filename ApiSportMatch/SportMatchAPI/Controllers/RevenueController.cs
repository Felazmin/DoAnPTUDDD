using System.Globalization;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;

namespace SportMatchAPI.Controllers;

[ApiController, Route("api/reports/revenue"), Authorize(Roles = "owner,employee")]
public sealed class RevenueController(SportMatchDbContext db) : ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> Get(DateOnly from, DateOnly to, string? venue, CancellationToken ct)
    {
        if (from.Year < 2000 || to.Year > 2100 || to < from || to.DayNumber - from.DayNumber > 92 || to == DateOnly.MaxValue) return BadRequest(new { message = "Chọn khoảng báo cáo tối đa 93 ngày." });
        await using var reportTransaction = await db.Database.BeginTransactionAsync(System.Data.IsolationLevel.Serializable, ct);
        var actor = Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
        var ids = User.IsInRole("owner") ? db.Venues.Where(v => v.OwnerId == actor).Select(v => v.Id) : StaffAccess.Venues(db, actor, "reports");
        if (!await ids.AnyAsync(ct)) return Forbid();
        if (venue is not null) { if (!await ids.ContainsAsync(venue, ct)) return NotFound(); ids = ids.Where(id => id == venue); }
        var start = new DateTimeOffset(from.ToDateTime(TimeOnly.MinValue), TimeSpan.FromHours(7));
        var end = new DateTimeOffset(to.AddDays(1).ToDateTime(TimeOnly.MinValue), TimeSpan.FromHours(7));
        var visible = from b in db.Bookings.AsNoTracking() join c in db.Courts on b.CourtId equals c.Id join v in db.Venues on c.VenueId equals v.Id where ids.Contains(v.Id) select new { b, venueName = v.Name, courtName = c.Name };
        var bookings = await visible.Where(x => x.b.PaidAt >= start && x.b.PaidAt < end || x.b.RefundedAt >= start && x.b.RefundedAt < end).OrderBy(x => x.b.Id).Take(5001).ToArrayAsync(ct);
        if (bookings.Length > 5000) return BadRequest(new { message = "Báo cáo quá lớn. Chọn khoảng ngày ngắn hơn." });
        var pending = await visible.Where(x => x.b.CancelledAt != null && x.b.RefundedAt == null).SumAsync(x => (long)x.b.RefundAmount, ct);
        var socialQuery = from o in db.SocialOrders.AsNoTracking() join e in db.SocialEvents on o.EventId equals e.Id where ids.Contains(e.VenueId) select o;
        var social = await socialQuery.Where(o => o.PaidAt >= start && o.PaidAt < end || o.RefundedAt >= start && o.RefundedAt < end).OrderBy(o=>o.Id).Take(5001).ToArrayAsync(ct);
        if (social.Length + bookings.Length > 5000) return BadRequest(new { message = "Báo cáo quá lớn. Chọn khoảng ngày ngắn hơn." });
        pending += await socialQuery.Where(o => o.CancelledAt != null && o.PaidAt != null && o.RefundedAt == null).SumAsync(o => (long)o.RefundAmount, ct);
        var tournamentQuery = from o in db.TournamentOrders.AsNoTracking() join e in db.TournamentEvents on o.EventId equals e.Id where ids.Contains(e.VenueId) select o;
        var tournament = await tournamentQuery.Where(o=>o.PaidAt>=start && o.PaidAt<end || o.RefundedAt>=start && o.RefundedAt<end).OrderBy(o=>o.Id).Take(5001).ToArrayAsync(ct);
        if(tournament.Length+social.Length+bookings.Length>5000) return BadRequest(new {message="Báo cáo quá lớn. Chọn khoảng ngày ngắn hơn."});
        pending += await tournamentQuery.Where(o=>o.CancelledAt!=null && o.PaidAt!=null && o.RefundedAt==null).SumAsync(o=>(long)o.RefundAmount,ct);
        var actors = bookings.SelectMany(x => new[] { x.b.PaidBy, x.b.RefundedBy }).Concat(social.SelectMany(o => new[] { o.PaidBy, o.RefundedBy })).Concat(tournament.SelectMany(o=>new[] {o.PaidBy,o.RefundedBy})).Where(x => x.HasValue).Select(x => x!.Value).Distinct().ToArray();
        var names = await db.Users.Where(u => actors.Contains(u.Id)).ToDictionaryAsync(u => u.Id, u => u.DisplayName, ct);
        var rows = new List<RevenueRow>();
        foreach (var x in bookings)
        {
            if (x.b.PaidAt >= start && x.b.PaidAt < end) rows.Add(new(x.b.Id, x.b.PaidAt.Value, "receipt", x.b.Total, x.venueName, x.courtName, x.b.ContactName, names.GetValueOrDefault(x.b.PaidBy ?? Guid.Empty, "")));
            if (x.b.RefundedAt >= start && x.b.RefundedAt < end) rows.Add(new(x.b.Id, x.b.RefundedAt.Value, "refund", x.b.RefundAmount, x.venueName, x.courtName, x.b.ContactName, names.GetValueOrDefault(x.b.RefundedBy ?? Guid.Empty, "")));
        }
        foreach (var o in social)
        {
            if (o.PaidAt >= start && o.PaidAt < end) rows.Add(new(o.Id, o.PaidAt.Value, "receipt", o.Total, o.VenueName, "Vé social · " + o.EventTitle, o.ContactName, names.GetValueOrDefault(o.PaidBy ?? Guid.Empty, ""), "social"));
            if (o.RefundedAt >= start && o.RefundedAt < end) rows.Add(new(o.Id, o.RefundedAt.Value, "refund", o.RefundAmount, o.VenueName, "Vé social · " + o.EventTitle, o.ContactName, names.GetValueOrDefault(o.RefundedBy ?? Guid.Empty, ""), "social"));
        }
        foreach(var o in tournament) {
            if(o.PaidAt>=start && o.PaidAt<end) rows.Add(new(o.Id,o.PaidAt.Value,"receipt",o.Total,o.VenueName,"Suất đội · "+o.EventTitle,o.ContactName,names.GetValueOrDefault(o.PaidBy??Guid.Empty,""),"tournament"));
            if(o.RefundedAt>=start && o.RefundedAt<end) rows.Add(new(o.Id,o.RefundedAt.Value,"refund",o.RefundAmount,o.VenueName,"Suất đội · "+o.EventTitle,o.ContactName,names.GetValueOrDefault(o.RefundedBy??Guid.Empty,""),"tournament"));
        }
        var ordered = rows.OrderByDescending(x => x.At).ThenBy(x => x.BookingId).ToArray();
        long collected = rows.Where(x => x.Kind == "receipt").Sum(x => x.Amount), refunded = rows.Where(x => x.Kind == "refund").Sum(x => x.Amount);
        static string Cell(string s) { if (s.TrimStart().StartsWith('=') || s.TrimStart().StartsWith('+') || s.TrimStart().StartsWith('-') || s.TrimStart().StartsWith('@') || s.Contains('\t') || s.Contains('\r')) s = "'" + s; return "\"" + s.Replace("\"", "\"\"") + "\""; }
        var csv = "Thời điểm,Loại,Mã đơn,Cơ sở,Sân,Khách hàng,Người ghi nhận,Số tiền\r\n" + string.Join("\r\n", ordered.Select(x => string.Join(",", new[] { Cell(x.At.ToOffset(TimeSpan.FromHours(7)).ToString("dd/MM/yyyy HH:mm", CultureInfo.InvariantCulture)), Cell(x.Kind == "receipt" ? (x.Source == "tournament" ? "Xác nhận tiền giải đấu" : x.Source == "social" ? "Xác nhận tiền vé social" : "Thu tại sân") : "Hoàn tiền"), Cell(x.BookingId.ToString()), Cell(x.VenueName), Cell(x.CourtName), Cell(x.ContactName), Cell(x.ActorName), x.Amount.ToString(CultureInfo.InvariantCulture) })));
        var serviceB = visible.Where(x=>x.b.Date>=from && x.b.Date<=to);
        var serviceS = socialQuery.Where(o=>o.Start>=start && o.Start<end);
        var serviceT = tournamentQuery.Where(o=>o.Start>=start && o.Start<end);
        var activity = new[] {
            new {source="booking",orders=await serviceB.CountAsync(ct),cancelled=await serviceB.CountAsync(x=>x.b.CancelledAt!=null,ct),attended=await serviceB.CountAsync(x=>x.b.CancelledAt==null&&(x.b.Attendance=="checked_in"||x.b.Attendance=="completed"),ct)},
            new {source="social",orders=await serviceS.CountAsync(ct),cancelled=await serviceS.CountAsync(o=>o.CancelledAt!=null,ct),attended=await serviceS.CountAsync(o=>o.CancelledAt==null&&o.CheckedInAt!=null,ct)},
            new {source="tournament",orders=await serviceT.CountAsync(ct),cancelled=await serviceT.CountAsync(o=>o.CancelledAt!=null,ct),attended=await serviceT.CountAsync(o=>o.CancelledAt==null&&o.CheckedInAt!=null,ct)}
        };
        return Ok(new { from, to, collected, refunded, net = collected - refunded, pendingRefund = pending, rows = ordered, csv, activity });
    }
    sealed record RevenueRow(Guid BookingId, DateTimeOffset At, string Kind, long Amount, string VenueName, string CourtName, string ContactName, string ActorName, string Source = "booking");
}
