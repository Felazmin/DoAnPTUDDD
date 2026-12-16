using System.ComponentModel.DataAnnotations;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed record CourtTypeSave(Guid RequestId,
    [Required, StringLength(80, MinimumLength=3)] string Name,
    [Required, StringLength(40)] string Sport,
    [Required, StringLength(1000, MinimumLength=5)] string Description,
    [StringLength(64)] string Revision="");
public sealed record CourtTypeTransition(Guid RequestId, [Required,StringLength(64)] string Revision,
    [Required,StringLength(16)] string State, [StringLength(300)] string Reason="");

public sealed partial class EngagementController
{
    object CourtTypeView(ManagedCourtType t) => new {t.Id,t.Name,t.Sport,t.Description,t.State,t.Reason,t.CreatedAt,t.UpdatedAt,
        own=t.OwnerId==Actor,revision=Rev(t.Revision)};
    [HttpGet("court-types"), AllowAnonymous]
    public Task<IActionResult> PublicCourtTypes(int page=1,string search="",CancellationToken ct=default) =>
        CourtTypeList(db.Set<ManagedCourtType>().Where(t=>t.State=="approved"&&db.Users.Any(u=>u.Id==t.OwnerId&&u.Active)),page,search,"all",ct);
    [HttpGet("manage/court-types"), Authorize(Roles="owner,admin")]
    public Task<IActionResult> ManageCourtTypes(int page=1,string search="",string state="all",CancellationToken ct=default) =>
        CourtTypeList(db.Set<ManagedCourtType>().Where(t=>Admin||t.OwnerId==Actor),page,search,state,ct);
    async Task<IActionResult> CourtTypeList(IQueryable<ManagedCourtType> query,int page,string search,string state,CancellationToken ct)
    {
        if(!Page(page,search)||!new[]{"all","draft","pending","approved","rejected","supplement","suspended"}.Contains(state))return BadRequest();
        query=query.Where(t=>(state=="all"||t.State==state)&&(EF.Functions.Collate(t.Name,"Latin1_General_100_CI_AI").Contains(search)||EF.Functions.Collate(t.Sport,"Latin1_General_100_CI_AI").Contains(search)));
        var total=await query.CountAsync(ct);
        var rows=await query.AsNoTracking().OrderByDescending(t=>t.UpdatedAt).ThenBy(t=>t.Id).Skip((page-1)*20).Take(20).ToListAsync(ct);
        return Ok(new{total,items=rows.Select(CourtTypeView)});
    }
    [HttpPost("court-types"), Authorize(Roles="owner")]
    public Task<IActionResult> CreateCourtType(CourtTypeSave r,CancellationToken ct)=>SaveCourtType(r.RequestId,r,true,ct);
    [HttpPut("court-types/{id:guid}"), Authorize(Roles="owner")]
    public Task<IActionResult> UpdateCourtType(Guid id,CourtTypeSave r,CancellationToken ct)=>SaveCourtType(id,r,false,ct);
    Task<IActionResult> SaveCourtType(Guid id,CourtTypeSave r,bool create,CancellationToken ct)=>Write(r.RequestId,create?"court-type.create":"court-type.update","court-type:"+id,r,async()=>{
        if(id==Guid.Empty||!Length(r.Name,3,80)||!Length(r.Description,5,1000)||!RoleCatalog.Sports.Contains(r.Sport))return BadRequest(new{message="Kiểm tra tên, mô tả và môn thể thao."});
        var t=await db.Set<ManagedCourtType>().SingleOrDefaultAsync(t=>t.Id==id,ct);
        if(create&&t!=null)return Changed();
        if(!create&&(t==null||t.OwnerId!=Actor))return NotFound();
        if(!create&&(Rev(t!.Revision)!=r.Revision||!new[]{"draft","rejected","supplement"}.Contains(t.State)))return Changed();
        var key=r.Name.Trim().ToUpperInvariant();
        await Lock(db,"court-type-name:"+r.Sport+":"+key,ct);
        if(await db.Set<ManagedCourtType>().AnyAsync(x=>x.Id!=id&&x.Sport==r.Sport&&x.NormalizedName==key,ct))return Conflict(new{message="Tên loại sân đã tồn tại trong môn này."});
        if(create){t=new ManagedCourtType{Id=id,OwnerId=Actor,CreatedAt=DateTimeOffset.UtcNow};db.Add(t);}
        t!.Name=r.Name.Trim();t.NormalizedName=key;t.Sport=r.Sport;t.Description=r.Description.Trim();t.State="draft";t.Reason="";t.UpdatedAt=DateTimeOffset.UtcNow;
        await db.SaveChangesAsync(ct);return Ok(CourtTypeView(t));
    },ct);
    [HttpPost("court-types/{id:guid}/transition"), Authorize(Roles="owner,admin")]
    public Task<IActionResult> TransitionCourtType(Guid id,CourtTypeTransition r,CancellationToken ct)=>Write(r.RequestId,"court-type.transition","court-type:"+id,r,async()=>{
        var t=await db.Set<ManagedCourtType>().SingleOrDefaultAsync(t=>t.Id==id,ct);
        if(t==null||!Admin&&t.OwnerId!=Actor)return NotFound();
        if(Rev(t.Revision)!=r.Revision)return Changed();
        var allowed=Admin
            ? t.State=="pending"&&new[]{"approved","rejected","supplement"}.Contains(r.State)||t.State=="approved"&&r.State=="suspended"||t.State=="suspended"&&r.State=="approved"
            : t.State=="draft"&&r.State=="pending"||t.State=="pending"&&r.State=="draft";
        if(!allowed)return Changed();
        if(Admin&&!Length(r.Reason,5,300))return BadRequest(new{message="Nhập lý do xử lý từ 5 đến 300 ký tự."});
        t.State=r.State;t.Reason=Admin?r.Reason.Trim():"";t.UpdatedAt=DateTimeOffset.UtcNow;
        await db.SaveChangesAsync(ct);return Ok(CourtTypeView(t));
    },ct);

    [HttpGet("admin/activities"), Authorize(Roles="admin")]
    public async Task<IActionResult> AdminActivities(int page=1,string search="",string kind="all",string state="all",CancellationToken ct=default)
    {
        if(!Page(page,search)||!new[]{"all","social","tournament"}.Contains(kind)||!new[]{"all","active","paused","cancelled"}.Contains(state))return BadRequest();
        var social=db.SocialEvents.Select(e=>new{e.Id,Kind="social",e.VenueId,e.Title,e.Description,e.Start,e.Minutes,e.Capacity,e.Price,e.Active,e.CancelledAt});
        var tournaments=db.TournamentEvents.Select(e=>new{e.Id,Kind="tournament",e.VenueId,e.Title,e.Description,e.Start,e.Minutes,e.Capacity,e.Price,e.Active,e.CancelledAt});
        var query=from e in social.Concat(tournaments) join v in db.Venues on e.VenueId equals v.Id
            where (kind=="all"||e.Kind==kind)&&(state=="all"||state=="cancelled"&&e.CancelledAt!=null||state=="paused"&&e.CancelledAt==null&&!e.Active||state=="active"&&e.CancelledAt==null&&e.Active)
                && (EF.Functions.Collate(e.Title,"Latin1_General_100_CI_AI").Contains(search)||EF.Functions.Collate(v.Name,"Latin1_General_100_CI_AI").Contains(search))
            select new{e.Id,e.Kind,e.Title,e.Description,e.Start,e.Minutes,e.Capacity,e.Price,e.Active,e.CancelledAt,venueId=v.Id,venueName=v.Name,v.Sport};
        var total=await query.CountAsync(ct);var items=await query.OrderByDescending(e=>e.Start).ThenBy(e=>e.Kind).ThenBy(e=>e.Id).Skip((page-1)*20).Take(20).ToArrayAsync(ct);
        return Ok(new{total,items});
    }
}
