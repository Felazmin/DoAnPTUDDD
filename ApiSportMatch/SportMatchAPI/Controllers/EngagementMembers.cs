using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed record EngagementMemberReview(Guid RequestId,string Revision,bool Approve,string Note);
public sealed record EngagementMemberRemove(Guid RequestId,string Revision,string Note);

public sealed partial class EngagementController
{
    async Task<object> MemberView(CommunityMember m,CancellationToken ct,string? state=null)
    {
        var ownerId=await db.Set<CommunityGroup>().Where(g=>g.Id==m.GroupId).Select(g=>g.OwnerId).SingleAsync(ct);
        var isOwner=m.UserId==ownerId;var currentState=state??m.State;
        return new{m.Id,name=await db.Users.Where(u=>u.Id==m.UserId).Select(u=>u.DisplayName).SingleAsync(ct),state=currentState,revision=Rev(m.Revision),isOwner,canReview=!isOwner&&currentState=="pending",canRemove=!isOwner&&currentState=="approved"};
    }
    [HttpGet("groups/{id}/members")]
    public async Task<IActionResult> Members(string id,[FromQuery]int page=1,[FromQuery]string state="all",CancellationToken ct=default)
    {
        if(!Page(page,"")||!new[]{"all","pending","approved"}.Contains(state))return BadRequest();if(id=="public"||!await db.Set<CommunityGroup>().AnyAsync(g=>g.Id==id&&(Admin||g.OwnerId==Actor),ct))return NotFound();
        var q=db.Set<CommunityMember>().Where(m=>m.GroupId==id&&(state=="all"||m.State==state));var total=await q.CountAsync(ct);var rows=await q.AsNoTracking().OrderByDescending(m=>m.JoinedAt).ThenBy(m=>m.Id).Skip((page-1)*20).Take(20).ToListAsync(ct);var items=new List<object>();foreach(var m in rows)items.Add(await MemberView(m,ct));return Ok(new{items,total});
    }
    [HttpPost("groups/{id}/members/{memberId:guid}/review")]
    public Task<IActionResult> ReviewMember(string id,Guid memberId,EngagementMemberReview r,CancellationToken ct)=>MemberWrite(id,memberId,r.RequestId,r.Revision,r.Note,r.Approve,"member.review",r,ct);
    [HttpPost("groups/{id}/members/{memberId:guid}/remove")]
    public Task<IActionResult> RemoveMember(string id,Guid memberId,EngagementMemberRemove r,CancellationToken ct)=>MemberWrite(id,memberId,r.RequestId,r.Revision,r.Note,false,"member.remove",r,ct);
    Task<IActionResult> MemberWrite(string id,Guid memberId,Guid requestId,string revision,string note,bool approve,string operation,object input,CancellationToken ct)=>Write(requestId,operation+":"+memberId,"group:"+id,input,async()=>{
        if(!Length(note,5,300)||id=="public")return BadRequest();var g=await db.Set<CommunityGroup>().SingleOrDefaultAsync(g=>g.Id==id&&(Admin||g.OwnerId==Actor),ct);if(g is null)return NotFound();
        var m=await db.Set<CommunityMember>().SingleOrDefaultAsync(m=>m.GroupId==id&&m.Id==memberId,ct);if(m is null)return NotFound();if(Rev(m.Revision)!=revision||m.UserId==g.OwnerId)return Changed();
        if(approve){if(g.State!="approved"||!await PublicGroups().AnyAsync(x=>x.Id==id,ct)||m.State!="pending"||await db.Set<CommunityMember>().CountAsync(m=>m.GroupId==id&&m.State=="approved",ct)>=g.Capacity)return Changed();m.State="approved";}else db.Remove(m);
        g.UpdatedAt=DateTimeOffset.UtcNow;db.Entry(g).Property(g=>g.UpdatedAt).IsModified=true;await db.SaveChangesAsync(ct);return Ok(new{member=await MemberView(m,ct,approve?null:"none"),group=await GroupView(g,ct)});
    },ct);
}


