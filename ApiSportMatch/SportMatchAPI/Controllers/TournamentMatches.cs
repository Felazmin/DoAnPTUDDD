using System.ComponentModel.DataAnnotations;
using System.Text.Json;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed record TournamentMatchRequest(Guid RequestId, Guid First, Guid Second, DateTimeOffset Start, [Range(1,int.MaxValue)] int CourtId);
public sealed record TournamentMatchChange(Guid RequestId, [Required,StringLength(64)] string Revision, DateTimeOffset? Start=null, int? CourtId=null, int? FirstScore=null, int? SecondScore=null, [Required(AllowEmptyStrings=true),StringLength(300)] string Note="");
public sealed partial class TournamentController
{
    async Task<bool> ReadTournament(TournamentEvent e,CancellationToken ct) => await Can(e.VenueId,"schedule",ct) || Customer && await db.TournamentOrders.AnyAsync(o=>o.EventId==e.Id && o.CustomerId==Actor,ct);
    async Task<object> MatchView(TournamentMatch m,CancellationToken ct)
    {
        var e=await db.TournamentEvents.AsNoTracking().SingleAsync(e=>e.Id==m.EventId,ct);
        var teams=await db.TournamentOrders.AsNoTracking().Where(o=>o.Id==m.First || o.Id==m.Second).ToListAsync(ct);
        var a=teams.Single(o=>o.Id==m.First);var b=teams.Single(o=>o.Id==m.Second);var now=DateTimeOffset.UtcNow;
        var manage=!Admin && await Can(e.VenueId,"schedule",ct);var valid=teams.All(o=>o.CancelledAt==null && o.PaidAt!=null && o.CancellationState!="requested");
        var audit=await db.TournamentMatchActions.AsNoTracking().Where(x=>x.MatchId==m.Id).OrderByDescending(x=>x.CreatedAt).Take(30).Select(x=>new {x.Kind,x.Note,x.CreatedAt}).ToArrayAsync(ct);
        return new {m.Id,m.EventId,m.First,m.Second,firstTeam=a.TeamName,secondTeam=b.TeamName,m.Start,end=m.Start.AddMinutes(30),m.CourtId,courtName=await db.Courts.Where(c=>c.Id==m.CourtId).Select(c=>c.Name).SingleAsync(ct),m.State,m.FirstScore,m.SecondScore,m.Note,revision=TournamentRules.Rev(m.Revision),audit,serverNow=now,
            canReschedule=manage && e.CancelledAt==null && m.State=="scheduled" && m.Start>now && valid,
            canFinish=manage && e.CancelledAt==null && m.State=="scheduled" && m.Start.AddMinutes(30)<=now && valid && teams.All(o=>o.CheckedInAt!=null),
            canCancel=manage && m.State=="scheduled",canCorrect=Admin && m.State=="completed" && m.Start.AddMinutes(30)<=now};
    }
    [HttpGet("events/{id:guid}/matches"),Authorize(Roles="customer,owner,employee,admin")]
    public async Task<IActionResult> Matches(Guid id,bool mine=false,CancellationToken ct=default)
    {
        var e=await db.TournamentEvents.AsNoTracking().SingleOrDefaultAsync(e=>e.Id==id,ct);if(e==null || !await ReadTournament(e,ct))return NotFound();
        var now=DateTimeOffset.UtcNow;
        // Deliberately project team identity only: registration contact and payment evidence remain private.
        var teams=await db.TournamentOrders.AsNoTracking().Where(o=>o.EventId==id).OrderBy(o=>o.TeamName).ThenBy(o=>o.Id).Select(o=>new {o.Id,o.TeamName,cancelled=o.CancelledAt!=null || (o.PaymentState=="awaiting_proof" || o.PaymentState=="rejected") && o.Deadline<=now,eligible=o.PaidAt!=null && o.CancelledAt==null && o.CancellationState!="requested"}).ToArrayAsync(ct);
        var q=db.TournamentMatches.AsNoTracking().Where(m=>m.EventId==id);
        if(mine) { if(!Customer)return BadRequest();var own=db.TournamentOrders.Where(o=>o.EventId==id && o.CustomerId==Actor).Select(o=>o.Id);q=q.Where(m=>own.Contains(m.First)||own.Contains(m.Second)); }
        var rows=await q.OrderBy(m=>m.Start).ThenBy(m=>m.Id).ToListAsync(ct);var items=new List<object>();foreach(var m in rows)items.Add(await MatchView(m,ct));
        return Ok(new {items,teams,canSchedule=!Admin && await Can(e.VenueId,"schedule",ct) && e.CancelledAt==null && TournamentRules.End(e)>now,serverNow=now});
    }
    [HttpGet("events/{id:guid}/results"),HttpGet("events/{id:guid}/standings"),Authorize(Roles="customer,owner,employee,admin")]
    public async Task<IActionResult> Results(Guid id,CancellationToken ct)
    {
        var e=await db.TournamentEvents.AsNoTracking().SingleOrDefaultAsync(e=>e.Id==id,ct);if(e==null || !await ReadTournament(e,ct))return NotFound();
        var now=DateTimeOffset.UtcNow;var teams=await db.TournamentOrders.AsNoTracking().Where(o=>o.EventId==id).OrderBy(o=>o.TeamName).ThenBy(o=>o.Id).ToListAsync(ct);var matches=await db.TournamentMatches.AsNoTracking().Where(m=>m.EventId==id && m.State=="completed").ToListAsync(ct);
        return Ok(teams.Select(o=>{var own=matches.Where(m=>m.First==o.Id || m.Second==o.Id).ToArray();var wins=own.Count(m=>m.First==o.Id?m.FirstScore>m.SecondScore:m.SecondScore>m.FirstScore);var scored=own.Sum(m=>m.First==o.Id?m.FirstScore!.Value:m.SecondScore!.Value);var conceded=own.Sum(m=>m.First==o.Id?m.SecondScore!.Value:m.FirstScore!.Value);return new {ticketId=o.Id,team=o.TeamName,o.TeamName,cancelled=o.CancelledAt!=null||TournamentRules.Expired(o,now),played=own.Length,wins,losses=own.Length-wins,scored,conceded,difference=scored-conceded};}));
    }
    static bool ValidStart(DateTimeOffset s) => s.Year>=2020 && s.Year<=2100 && s.ToOffset(TimeSpan.FromHours(7)).TimeOfDay.Ticks%(TimeSpan.TicksPerMinute*30)==0;
    async Task<string?> ValidateMatch(TournamentEvent e,Guid id,Guid first,Guid second,DateTimeOffset start,int court,CancellationToken ct)
    {
        if(first==second || first==Guid.Empty || second==Guid.Empty || !ValidStart(start) || start<=DateTimeOffset.UtcNow || start<e.Start || start.AddMinutes(30)>TournamentRules.End(e) || e.CancelledAt!=null)return "Hai đội khác nhau, giờ tương lai tròn/nửa giờ và nằm trong giải.";
        if(!await db.TournamentCourts.AnyAsync(c=>c.EventId==e.Id && c.CourtId==court && db.Courts.Any(x=>x.Id==court && x.Active),ct))return "Chọn sân đang mở đã phân cho giải.";
        if(await db.TournamentOrders.CountAsync(o=>o.EventId==e.Id && (o.Id==first || o.Id==second) && o.CancelledAt==null && o.PaidAt!=null && o.CancellationState!="requested",ct)!=2)return "Hai đội phải đã xác nhận tiền, còn hiệu lực và cùng giải.";
        var end=start.AddMinutes(30);var before=start.AddMinutes(-30);
        if(await db.TournamentMatches.AnyAsync(m=>m.Id!=id && m.State!="cancelled" && m.Start<end && m.Start>before && (m.CourtId==court || m.First==first || m.First==second || m.Second==first || m.Second==second),ct))return "Trùng sân hoặc đội với trận khác.";
        return null;
    }
    [HttpPost("events/{id:guid}/matches"),Authorize(Roles="owner,employee")]
    public async Task<IActionResult> ScheduleMatch(Guid id,TournamentMatchRequest r,CancellationToken ct)
    {
        if(r.RequestId==Guid.Empty || !ValidStart(r.Start))return BadRequest();var hint=await db.TournamentEvents.AsNoTracking().SingleOrDefaultAsync(e=>e.Id==id,ct);if(hint==null)return NotFound();
        await using var tx=await db.Database.BeginTransactionAsync(ct);await Lock(hint,ct);await TournamentRules.RequestLock(db,r.RequestId,ct);if(!await Can(hint.VenueId,"schedule",ct))return NotFound();
        var hash=TournamentRules.Hash(r);var old=await db.TournamentMatches.SingleOrDefaultAsync(m=>m.Id==r.RequestId,ct);if(old!=null)return old.EventId==id && old.CreateHash==hash?Ok(await MatchView(old,ct)):Changed();
        var e=await db.TournamentEvents.SingleAsync(e=>e.Id==id,ct);var error=await ValidateMatch(e,r.RequestId,r.First,r.Second,r.Start,r.CourtId,ct);if(error!=null)return Changed(error);
        var m=new TournamentMatch {Id=r.RequestId,EventId=id,First=r.First,Second=r.Second,Start=r.Start,CourtId=r.CourtId,CreateHash=hash};db.TournamentMatches.Add(m);await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);return StatusCode(201,await MatchView(m,ct));
    }
    [HttpPost("matches/{id:guid}/reschedule"),Authorize(Roles="owner,employee")]
    public Task<IActionResult> RescheduleMatch(Guid id,TournamentMatchChange r,CancellationToken ct)=>ChangeMatch(id,"reschedule",r,ct);
    [HttpPost("matches/{id:guid}/result"),Authorize(Roles="owner,employee")]
    public Task<IActionResult> FinishMatch(Guid id,TournamentMatchChange r,CancellationToken ct)=>ChangeMatch(id,"result",r,ct);
    [HttpPost("matches/{id:guid}/correct-result"),Authorize(Roles="admin")]
    public Task<IActionResult> CorrectMatch(Guid id,TournamentMatchChange r,CancellationToken ct)=>ChangeMatch(id,"correct_result",r,ct);
    [HttpPost("matches/{id:guid}/cancel"),Authorize(Roles="owner,employee")]
    public Task<IActionResult> CancelMatch(Guid id,TournamentMatchChange r,CancellationToken ct)=>ChangeMatch(id,"cancel",r,ct);
    async Task<IActionResult> ChangeMatch(Guid id,string kind,TournamentMatchChange r,CancellationToken ct)
    {
        if(r.RequestId==Guid.Empty || (kind!="result" && r.Note.Trim().Length<5) || r.Start.HasValue && !ValidStart(r.Start.Value))return BadRequest();
        var hint=await db.TournamentMatches.AsNoTracking().SingleOrDefaultAsync(m=>m.Id==id,ct);if(hint==null)return NotFound();var e=await db.TournamentEvents.AsNoTracking().SingleAsync(e=>e.Id==hint.EventId,ct);
        await using var tx=await db.Database.BeginTransactionAsync(ct);await Lock(e,ct);await TournamentRules.RequestLock(db,r.RequestId,ct);if(!await Can(e.VenueId,"schedule",ct))return NotFound();
        var m=await db.TournamentMatches.SingleAsync(m=>m.Id==id,ct);var hash=TournamentRules.Hash(r);var replay=await db.TournamentMatchActions.SingleOrDefaultAsync(a=>a.Id==r.RequestId,ct);
        if(replay!=null)return replay.MatchId==id && replay.ActorId==Actor && replay.Kind==kind && replay.Hash==hash?Ok(await MatchView(m,ct)):Changed();
        if(TournamentRules.Rev(m.Revision)!=r.Revision)return Changed();var now=DateTimeOffset.UtcNow;
        var before=JsonSerializer.Serialize(new {m.Start,m.CourtId,m.State,m.FirstScore,m.SecondScore,m.Note});
        if(kind=="reschedule") {
            if(m.State!="scheduled" || m.Start<=now || !r.Start.HasValue || !r.CourtId.HasValue || r.Start==m.Start && r.CourtId==m.CourtId)return Changed();
            var error=await ValidateMatch(e,id,m.First,m.Second,r.Start.Value,r.CourtId.Value,ct);if(error!=null)return Changed(error);m.Start=r.Start.Value;m.CourtId=r.CourtId.Value;
        } else if(kind=="cancel") { if(m.State!="scheduled")return Changed();m.State="cancelled"; }
        else {
            if(r.FirstScore is null or <0 or >99 || r.SecondScore is null or <0 or >99 || r.FirstScore==r.SecondScore)return BadRequest(new {message="Điểm 0–99, không hòa."});
            if(now<m.Start.AddMinutes(30) || (kind=="result"?m.State!="scheduled":m.State!="completed"))return Changed("Chỉ ghi hoặc sửa kết quả sau giờ kết thúc trận.");
            if(kind=="result" && (e.CancelledAt!=null || await db.TournamentOrders.CountAsync(o=>(o.Id==m.First || o.Id==m.Second) && o.CancelledAt==null && o.PaidAt!=null && o.CheckedInAt!=null && o.CancellationState!="requested",ct)!=2))return Changed("Cả hai đội còn hiệu lực và đã check-in.");
            if(kind=="correct_result" && m.FirstScore==r.FirstScore && m.SecondScore==r.SecondScore)return Changed("Điểm mới phải khác kết quả hiện tại.");
            m.State="completed";m.FirstScore=r.FirstScore;m.SecondScore=r.SecondScore;
        }
        m.Note=r.Note.Trim();db.TournamentMatchActions.Add(new TournamentMatchAction {Id=r.RequestId,MatchId=id,ActorId=Actor,Kind=kind,Hash=hash,Note=m.Note,BeforeJson=before,AfterJson=JsonSerializer.Serialize(new {m.Start,m.CourtId,m.State,m.FirstScore,m.SecondScore,m.Note}),CreatedAt=now});
        await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);return Ok(await MatchView(m,ct));
    }
}
