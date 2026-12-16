using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed partial class EngagementController
{
    IQueryable<SupportTicket> PrivateTickets()=>db.Set<SupportTicket>().Where(t=>Admin||t.CreatorId==Actor);
    async Task<object> MessageView(SupportMessage m,CancellationToken ct)=>new{m.Id,authorName=await db.Users.Where(u=>u.Id==m.AuthorId).Select(u=>u.DisplayName).SingleAsync(ct),m.Message,m.CreatedAt};
    async Task<object> TicketView(SupportTicket t,CancellationToken ct)
    {
        var rows=await db.Set<SupportMessage>().AsNoTracking().Where(m=>m.TicketId==t.Id).OrderByDescending(m=>m.CreatedAt).ThenBy(m=>m.Id).Take(20).ToListAsync(ct);var messages=new List<object>();foreach(var m in rows)messages.Add(await MessageView(m,ct));
        var requester=await db.Users.Where(u=>u.Id==t.CreatorId).Select(u=>new{u.DisplayName,u.Role}).SingleAsync(ct);
        return new{t.Id,requesterName=requester.DisplayName,requesterRole=requester.Role,t.Subject,t.Message,t.CreatedAt,t.Closed,t.StateNote,revision=Rev(t.Revision),t.ReferenceKind,t.ReferenceId,messages,messagesTotal=await db.Set<SupportMessage>().CountAsync(m=>m.TicketId==t.Id,ct),canReply=!t.Closed,canClose=true};
    }
    [HttpGet("tickets")]
    public async Task<IActionResult> Tickets([FromQuery]int page=1,[FromQuery]string state="all",[FromQuery]string search="",CancellationToken ct=default)
    {
        if(!Page(page,search)||!new[]{"all","open","closed"}.Contains(state))return BadRequest();var q=PrivateTickets().Where(t=>(state=="all"||t.Closed==(state=="closed"))&&(EF.Functions.Collate(t.Subject,"Latin1_General_100_CI_AI").Contains(search)||EF.Functions.Collate(t.Message,"Latin1_General_100_CI_AI").Contains(search)));var total=await q.CountAsync(ct);var rows=await q.AsNoTracking().OrderByDescending(t=>t.CreatedAt).ThenBy(t=>t.Id).Skip((page-1)*20).Take(20).ToListAsync(ct);var items=new List<object>();foreach(var t in rows)items.Add(await TicketView(t,ct));return Ok(new{items,total});
    }
    [HttpGet("tickets/{id:guid}")]
    public async Task<IActionResult> TicketDetail(Guid id,CancellationToken ct){var t=await PrivateTickets().AsNoTracking().SingleOrDefaultAsync(t=>t.Id==id,ct);return t is null?NotFound():Ok(await TicketView(t,ct));}
    [HttpGet("tickets/{id:guid}/messages")]
    public async Task<IActionResult> TicketMessages(Guid id,[FromQuery]int page=1,CancellationToken ct=default)
    {
        if(!Page(page,""))return BadRequest();if(!await PrivateTickets().AnyAsync(t=>t.Id==id,ct))return NotFound();var q=db.Set<SupportMessage>().Where(m=>m.TicketId==id);var total=await q.CountAsync(ct);var rows=await q.AsNoTracking().OrderByDescending(m=>m.CreatedAt).ThenBy(m=>m.Id).Skip((page-1)*20).Take(20).ToListAsync(ct);var items=new List<object>();foreach(var m in rows)items.Add(await MessageView(m,ct));return Ok(new{items,total});
    }
    async Task<bool> ReferenceAllowed(string kind,Guid id,CancellationToken ct)
    {
        Guid customer;string? venue;
        if(kind=="booking"){
            var row=await (from b in db.Bookings join c in db.Courts on b.CourtId equals c.Id where b.Id==id select new{b.CustomerId,c.VenueId}).SingleOrDefaultAsync(ct);if(row is null)return false;customer=row.CustomerId;venue=row.VenueId;
        }else if(kind=="social"){
            var row=await (from o in db.SocialOrders join e in db.SocialEvents on o.EventId equals e.Id where o.Id==id select new{o.CustomerId,e.VenueId}).SingleOrDefaultAsync(ct);if(row is null)return false;customer=row.CustomerId;venue=row.VenueId;
        }else{
            var row=await (from o in db.TournamentOrders join e in db.TournamentEvents on o.EventId equals e.Id where o.Id==id select new{o.CustomerId,e.VenueId}).SingleOrDefaultAsync(ct);if(row is null)return false;customer=row.CustomerId;venue=row.VenueId;
        }
        // Admin does not get a bypass for linking another person's private order.
        return customer==Actor||User.IsInRole("owner")&&await db.Venues.AnyAsync(v=>v.Id==venue&&v.OwnerId==Actor,ct)||User.IsInRole("employee")&&await StaffAccess.Venues(db,Actor,"schedule").ContainsAsync(venue,ct);
    }
    [HttpPost("tickets")]
    public Task<IActionResult> CreateTicket(EngagementTicketRequest r,CancellationToken ct)=>Write(r.RequestId,"ticket.create","ticket:"+r.RequestId,r,async()=>{
        if(!Length(r.Subject,1,80)||!Length(r.Message,10,1000)||!new[]{"none","booking","social","tournament"}.Contains(r.ReferenceKind)||(r.ReferenceKind=="none"?r.ReferenceId!=null:r.ReferenceId is null||r.ReferenceId==Guid.Empty))return BadRequest();
        if(r.ReferenceKind!="none"&&!await ReferenceAllowed(r.ReferenceKind,r.ReferenceId!.Value,ct))return NotFound();
        var t=new SupportTicket{Id=r.RequestId,CreatorId=Actor,Subject=r.Subject.Trim(),Message=r.Message.Trim(),ReferenceKind=r.ReferenceKind,ReferenceId=r.ReferenceId,CreatedAt=DateTimeOffset.UtcNow,UpdatedAt=DateTimeOffset.UtcNow};db.Add(t);await db.SaveChangesAsync(ct);return Ok(await TicketView(t,ct));
    },ct);
    [HttpPost("tickets/{id:guid}/messages")]
    public Task<IActionResult> Reply(Guid id,EngagementReply r,CancellationToken ct)=>Write(r.RequestId,"ticket.reply","ticket:"+id,r,async()=>{
        if(!Length(r.Message,1,2000))return BadRequest();var t=await PrivateTickets().SingleOrDefaultAsync(t=>t.Id==id,ct);if(t is null)return NotFound();if(t.Closed||Rev(t.Revision)!=r.Revision)return Changed();db.Add(new SupportMessage{Id=r.RequestId,TicketId=id,AuthorId=Actor,Message=r.Message.Trim(),CreatedAt=DateTimeOffset.UtcNow});t.UpdatedAt=DateTimeOffset.UtcNow;db.Entry(t).Property(t=>t.UpdatedAt).IsModified=true;await db.SaveChangesAsync(ct);return Ok(await TicketView(t,ct));
    },ct);
    [HttpPost("tickets/{id:guid}/state")]
    public Task<IActionResult> TicketState(Guid id,EngagementTicketState r,CancellationToken ct)=>Write(r.RequestId,"ticket.state","ticket:"+id,r,async()=>{
        if(!Length(r.Note,5,300))return BadRequest();var t=await PrivateTickets().SingleOrDefaultAsync(t=>t.Id==id,ct);if(t is null)return NotFound();if(Rev(t.Revision)!=r.Revision)return Changed();t.Closed=r.Closed;t.StateNote=r.Note.Trim();t.UpdatedAt=DateTimeOffset.UtcNow;db.Entry(t).Property(t=>t.UpdatedAt).IsModified=true;await db.SaveChangesAsync(ct);return Ok(await TicketView(t,ct));
    },ct);
}



