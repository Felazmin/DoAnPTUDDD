using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

[ApiController, Route("api/owner/customers"), Authorize(Roles="owner")]
public sealed class OwnerCustomersController(SportMatchDbContext db):ControllerBase
{
    [HttpGet]
    public async Task<IActionResult> List(int page=1,string search="",string filter="all",CancellationToken ct=default)
    {
        if(page<1||page>10000||search.Length>100||!new[]{"all","returning","new"}.Contains(filter))return BadRequest();
        var actor=Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
        // Include only bookings at venues this owner manages; never global user/profile contacts.
        var visible=from b in db.Bookings.AsNoTracking() join c in db.Courts on b.CourtId equals c.Id
            join v in db.Venues on c.VenueId equals v.Id where v.OwnerId==actor select b;
        var grouped=visible.GroupBy(b=>b.CustomerId).Select(g=>new{
            id=g.Key,bookings=g.Count(),activeBookings=g.Count(b=>b.CancelledAt==null),
            collected=g.Sum(b=>b.PaidAt==null?0L:(long)b.Total),refunded=g.Sum(b=>b.RefundedAt==null?0L:(long)b.RefundAmount),
            lastDate=g.Max(b=>b.Date)});
        var query=grouped.Where(x=>filter=="all"||filter=="returning"&&x.bookings>1||filter=="new"&&x.bookings==1);
        var contacts=query.Select(g=>new{g.id,
            name=visible.Where(b=>b.CustomerId==g.id).OrderByDescending(b=>b.CreatedAt).ThenBy(b=>b.Id).Select(b=>b.ContactName).FirstOrDefault(),
            phone=visible.Where(b=>b.CustomerId==g.id).OrderByDescending(b=>b.CreatedAt).ThenBy(b=>b.Id).Select(b=>b.ContactPhone).FirstOrDefault(),
            g.bookings,g.activeBookings,g.collected,g.refunded,g.lastDate});
        var rows=contacts.Where(x=>EF.Functions.Collate(x.name!,"Latin1_General_100_CI_AI").Contains(search)||x.phone!.Contains(search));
        var total=await rows.CountAsync(ct);
        var items=await rows.OrderByDescending(x=>x.lastDate).ThenBy(x=>x.id).Skip((page-1)*20).Take(20).ToArrayAsync(ct);
        return Ok(new{total,items});
    }
}
