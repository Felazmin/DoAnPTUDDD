using System.Data;
using System.Globalization;
using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

[ApiController,Authorize(Roles="admin,owner,employee"),Route("api/reports/summary")]
public sealed class SystemReportsController(SportMatchDbContext db):ControllerBase {
    [HttpGet]
    public async Task<IActionResult> Get(DateOnly from,DateOnly to,string? venue=null,string? sport=null,CancellationToken ct=default){
        var today=DateOnly.FromDateTime(DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7)).DateTime);
        if(from.Year<2000||to>today||to<from||to.DayNumber-from.DayNumber>92||sport?.Length>50||venue?.Length>80)return BadRequest(new{message="Chọn khoảng báo cáo từ năm 2000 đến hôm nay, tối đa 93 ngày."});
        var actor=Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);var admin=User.IsInRole("admin");
        var venues=db.Venues.AsNoTracking().AsQueryable();
        if(!admin){var scope=User.IsInRole("owner")?db.Venues.Where(v=>v.OwnerId==actor).Select(v=>v.Id):StaffAccess.Venues(db,actor,"reports");if(!await scope.AnyAsync(ct))return Forbid();venues=venues.Where(v=>scope.Contains(v.Id));}
        if(venue!=null){if(!await venues.AnyAsync(v=>v.Id==venue,ct))return NotFound();venues=venues.Where(v=>v.Id==venue);}
        if(!string.IsNullOrWhiteSpace(sport))venues=venues.Where(v=>v.Sport==sport);
        var ids=venues.Select(v=>v.Id);var start=new DateTimeOffset(from.ToDateTime(TimeOnly.MinValue),TimeSpan.FromHours(7));var end=new DateTimeOffset(to.AddDays(1).ToDateTime(TimeOnly.MinValue),TimeSpan.FromHours(7));
        await using var tx=await db.Database.BeginTransactionAsync(IsolationLevel.Serializable,ct);
        // Aggregate scalar facts only. No contacts, private messages, evidence, or bank details in reports.
        var facts=new List<Fact>();
        var hourly=from b in db.Bookings.AsNoTracking() join c in db.Courts on b.CourtId equals c.Id join v in venues on c.VenueId equals v.Id
                   where b.Date>=@from&&b.Date<=to||b.PaidAt>=start&&b.PaidAt<end||b.RefundedAt>=start&&b.RefundedAt<end
                   select new{b,v.Id,v.Name,v.Sport};
        var bs=await hourly.OrderBy(x=>x.b.Id).Take(20001).Select(x=>new{x.b.Id,x.b.CustomerId,x.b.Date,x.b.StartHour,x.b.Total,x.b.RefundAmount,x.b.PaidAt,x.b.RefundedAt,x.b.CancelledAt,x.b.Attendance,x.b.CancellationState,VenueId=x.Id,VenueName=x.Name,x.Sport}).ToArrayAsync(ct);
        facts.AddRange(bs.Select(x=>new Fact(x.Id,x.CustomerId,"booking",x.VenueId,x.VenueName,x.Sport,new DateTimeOffset(x.Date.ToDateTime(TimeOnly.MinValue).AddHours(x.StartHour),TimeSpan.FromHours(7)),x.Total,x.RefundAmount,x.PaidAt,x.RefundedAt,x.CancelledAt,x.Attendance is "checked_in" or "completed",1)));
        var sq=from o in db.SocialOrders.AsNoTracking() join e in db.SocialEvents on o.EventId equals e.Id join v in venues on e.VenueId equals v.Id select new{o,v.Id,v.Name,v.Sport};
        var ss=await sq.Where(x=>x.o.Start>=start&&x.o.Start<end||x.o.PaidAt>=start&&x.o.PaidAt<end||x.o.RefundedAt>=start&&x.o.RefundedAt<end).OrderBy(x=>x.o.Id).Take(20001).Select(x=>new{x.o.Id,x.o.CustomerId,x.o.Start,x.o.Total,x.o.RefundAmount,x.o.PaidAt,x.o.RefundedAt,x.o.CancelledAt,x.o.CheckedInAt,x.o.Quantity,VenueId=x.Id,VenueName=x.Name,x.Sport}).ToArrayAsync(ct);
        facts.AddRange(ss.Select(x=>new Fact(x.Id,x.CustomerId,"social",x.VenueId,x.VenueName,x.Sport,x.Start,x.Total,x.RefundAmount,x.PaidAt,x.RefundedAt,x.CancelledAt,x.CheckedInAt!=null,x.Quantity)));
        var tq=from o in db.TournamentOrders.AsNoTracking() join e in db.TournamentEvents on o.EventId equals e.Id join v in venues on e.VenueId equals v.Id select new{o,v.Id,v.Name,v.Sport};
        var ts=await tq.Where(x=>x.o.Start>=start&&x.o.Start<end||x.o.PaidAt>=start&&x.o.PaidAt<end||x.o.RefundedAt>=start&&x.o.RefundedAt<end).OrderBy(x=>x.o.Id).Take(20001).Select(x=>new{x.o.Id,x.o.CustomerId,x.o.Start,x.o.Total,x.o.RefundAmount,x.o.PaidAt,x.o.RefundedAt,x.o.CancelledAt,x.o.CheckedInAt,x.o.Quantity,VenueId=x.Id,VenueName=x.Name,x.Sport}).ToArrayAsync(ct);
        facts.AddRange(ts.Select(x=>new Fact(x.Id,x.CustomerId,"tournament",x.VenueId,x.VenueName,x.Sport,x.Start,x.Total,x.RefundAmount,x.PaidAt,x.RefundedAt,x.CancelledAt,x.CheckedInAt!=null,x.Quantity)));
        if(facts.Count>20000)return BadRequest(new{message="Báo cáo quá lớn. Hãy chọn khoảng ngày ngắn hơn hoặc một cơ sở."});
        bool Inside(DateTimeOffset? d)=>d>=start&&d<end;
        var service=facts.Where(f=>Inside(f.Start)).ToArray();
        var received=facts.Where(f=>Inside(f.Paid)).Sum(f=>f.Amount);var refunded=facts.Where(f=>Inside(f.Refunded)).Sum(f=>f.Refund);
        var pendingB=from b in db.Bookings join c in db.Courts on b.CourtId equals c.Id where ids.Contains(c.VenueId)&&b.PaidAt!=null&&b.CancelledAt!=null&&b.RefundedAt==null&&b.RefundAmount>0 select (long)b.RefundAmount;
        var pendingS=sq.Where(x=>x.o.PaidAt!=null&&x.o.CancelledAt!=null&&x.o.RefundedAt==null&&x.o.RefundAmount>0).Select(x=>(long)x.o.RefundAmount);
        var pendingT=tq.Where(x=>x.o.PaidAt!=null&&x.o.CancelledAt!=null&&x.o.RefundedAt==null&&x.o.RefundAmount>0).Select(x=>(long)x.o.RefundAmount);
        var pendingAmount=await pendingB.SumAsync(ct)+await pendingS.SumAsync(ct)+await pendingT.SumAsync(ct);var pendingCount=await pendingB.CountAsync(ct)+await pendingS.CountAsync(ct)+await pendingT.CountAsync(ct);
        var daily=Enumerable.Range(0,to.DayNumber-from.DayNumber+1).Select(i=>{
            var day=from.AddDays(i);bool On(DateTimeOffset? d)=>d.HasValue&&DateOnly.FromDateTime(d.Value.ToOffset(TimeSpan.FromHours(7)).DateTime)==day;
            var r=facts.Where(f=>On(f.Paid)).Sum(f=>f.Amount);var p=facts.Where(f=>On(f.Refunded)).Sum(f=>f.Refund);
            return new{date=day,collected=r,refunded=p,net=r-p,orders=service.Count(f=>On(f.Start))};
        }).ToArray();
        var bySource=new[]{"booking","social","tournament"}.Select(source=>{
            var a=service.Where(f=>f.Source==source).ToArray();return new{source,orders=a.Length,cancelled=a.Count(f=>f.Cancelled!=null),confirmed=a.Count(f=>f.Paid!=null&&f.Cancelled==null),attended=a.Count(f=>f.Attended&&f.Cancelled==null),units=a.Where(f=>f.Cancelled==null).Sum(f=>f.Units),collected=facts.Where(f=>f.Source==source&&Inside(f.Paid)).Sum(f=>f.Amount),refunded=facts.Where(f=>f.Source==source&&Inside(f.Refunded)).Sum(f=>f.Refund)};
        }).ToArray();
        var bySport=service.GroupBy(f=>f.Sport).OrderBy(g=>g.Key).Select(g=>new{sport=g.Key,orders=g.Count(),activeOrders=g.Count(f=>f.Cancelled==null)}).ToArray();
        object? system=null;
        if(admin)system=new{
            customers=await db.Users.CountAsync(u=>u.Role=="customer",ct),activeCustomers=await db.Users.CountAsync(u=>u.Role=="customer"&&u.Active,ct),owners=await db.Users.CountAsync(u=>u.Role=="owner",ct),employees=await db.Users.CountAsync(u=>u.Role=="employee",ct),
            newCustomers=await db.Users.CountAsync(u=>u.Role=="customer"&&u.RegisteredAt>=start&&u.RegisteredAt<end,ct),undatedCustomers=await db.Users.CountAsync(u=>u.Role=="customer"&&u.RegisteredAt==null,ct),
            pendingVenues=await db.Venues.CountAsync(v=>v.ReviewState=="pending",ct),pendingGroups=await db.Set<CommunityGroup>().CountAsync(g=>g.State=="pending",ct),openSupport=await db.Set<SupportTicket>().CountAsync(t=>!t.Closed,ct),
            publishedVenues=await venues.CountAsync(v=>v.HasPublished&&v.Active&&!v.AdminSuspended&&db.Users.Any(u=>u.Id==v.OwnerId&&u.Active),ct)
        };
        static string Cell(string value)=>"\""+(value.TrimStart().StartsWithAnyFormula()?"'":"")+value.Replace("\"","\"\"")+"\"";
        var csv="Ngày,Lượt sử dụng,Đã thu,Đã hoàn,Thu ròng\r\n"+string.Join("\r\n",daily.Select(d=>string.Join(',',Cell(d.date.ToString("yyyy-MM-dd",CultureInfo.InvariantCulture)),d.orders,d.collected,d.refunded,d.net)));
        return Ok(new{from,to,generatedAt=DateTimeOffset.UtcNow,timeZone="Asia/Ho_Chi_Minh",collected=received,refunded,net=received-refunded,pendingRefund=pendingAmount,pendingRefundCount=pendingCount,totalOrders=service.Length,activeOrders=service.Count(f=>f.Cancelled==null),cancelledOrders=service.Count(f=>f.Cancelled!=null),bookingCustomers=service.Select(f=>f.Customer).Distinct().Count(),venueCount=await venues.CountAsync(ct),bySource,bySport,daily,system,csv});
    }
    sealed record Fact(Guid Id,Guid Customer,string Source,string VenueId,string VenueName,string Sport,DateTimeOffset Start,long Amount,long Refund,DateTimeOffset? Paid,DateTimeOffset? Refunded,DateTimeOffset? Cancelled,bool Attended,int Units);
}
static class CsvSafety {
    public static bool StartsWithAnyFormula(this string value)=>value.Length>0&&"=+-@\t\r".Contains(value[0]);
}
