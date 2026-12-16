using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed partial class EngagementController
{
    async Task<object> GroupView(CommunityGroup g,CancellationToken ct)
    {
        var members=await db.Set<CommunityMember>().CountAsync(m=>m.GroupId==g.Id&&m.State=="approved",ct);var membershipState=await db.Set<CommunityMember>().Where(m=>m.GroupId==g.Id&&m.UserId==Actor).Select(m=>m.State).SingleOrDefaultAsync(ct)??"none";var joined=membershipState=="approved";var own=g.OwnerId==Actor;
        var active=await db.Users.AnyAsync(u=>u.Id==g.OwnerId&&u.Active,ct);
        return new{g.Id,g.Name,g.Description,g.Capacity,g.RequiresApproval,membershipState,members,joined,g.State,own,reason=own||Admin?g.Reason:null,revision=Rev(g.Revision),canManage=own,canManageMembers=own||Admin,canJoin=Actor!=Guid.Empty&&membershipState=="none"&&g.State=="approved"&&active&&(g.RequiresApproval||members<g.Capacity)};
    }
    [HttpGet("groups"),AllowAnonymous]
    public Task<IActionResult> Groups([FromQuery]bool mine=false,[FromQuery]int page=1,[FromQuery]string search="",CancellationToken ct=default)
    {
        if(mine&&Actor==Guid.Empty)return Task.FromResult<IActionResult>(Unauthorized());
        var q=mine?db.Set<CommunityGroup>().Where(g=>g.OwnerId==Actor||db.Set<CommunityMember>().Any(m=>m.GroupId==g.Id&&m.UserId==Actor)):PublicGroups();return GroupList(q,page,search,ct);
    }
    [HttpGet("admin/groups"),Authorize(Roles="admin")]
    public Task<IActionResult> AdminGroups([FromQuery]string state="all",[FromQuery]int page=1,[FromQuery]string search="",CancellationToken ct=default)=>!new[]{"all","pending","approved","suspended","rejected"}.Contains(state)?Task.FromResult<IActionResult>(BadRequest()):GroupList(db.Set<CommunityGroup>().Where(g=>state=="all"||g.State==state),page,search,ct);
    async Task<IActionResult> GroupList(IQueryable<CommunityGroup> q,int page,string search,CancellationToken ct)
    {
        if(!Page(page,search))return BadRequest();q=q.Where(g=>g.Id!="public"&&(EF.Functions.Collate(g.Name,"Latin1_General_100_CI_AI").Contains(search)||EF.Functions.Collate(g.Description,"Latin1_General_100_CI_AI").Contains(search)));var total=await q.CountAsync(ct);var rows=await q.AsNoTracking().OrderByDescending(g=>g.CreatedAt).ThenBy(g=>g.Id).Skip((page-1)*20).Take(20).ToListAsync(ct);var items=new List<object>();foreach(var g in rows)items.Add(await GroupView(g,ct));return Ok(new{items,total});
    }
    [HttpPost("groups"),Authorize(Roles="customer,owner")]
    public Task<IActionResult> CreateGroup(EngagementGroupRequest r,CancellationToken ct)=>Write(r.RequestId,"group.create","group:"+r.RequestId,r,async()=>{
        if(!Length(r.Name,1,80)||!Length(r.Description,10,1000)||r.Capacity is <2 or >500)return BadRequest();
        var g=new CommunityGroup{Id=r.RequestId.ToString(),OwnerId=Actor,Name=r.Name.Trim(),Description=r.Description.Trim(),Capacity=r.Capacity,RequiresApproval=r.RequiresApproval,CreatedAt=DateTimeOffset.UtcNow,UpdatedAt=DateTimeOffset.UtcNow};db.Add(g);db.Add(new CommunityMember{GroupId=g.Id,UserId=Actor,JoinedAt=g.CreatedAt});await db.SaveChangesAsync(ct);return Ok(await GroupView(g,ct));
    },ct);
    [HttpPut("groups/{id}"),Authorize(Roles="customer,owner")]
    public Task<IActionResult> UpdateGroup(string id,EngagementGroupRequest r,CancellationToken ct)=>Write(r.RequestId,"group.update","group:"+id,r,async()=>{
        if(id=="public"||!Length(r.Name,1,80)||!Length(r.Description,10,1000)||r.Capacity is <2 or >500)return BadRequest();var g=await db.Set<CommunityGroup>().SingleOrDefaultAsync(g=>g.Id==id&&g.OwnerId==Actor,ct);if(g is null)return NotFound();if(Rev(g.Revision)!=r.Revision||g.Capacity!=r.Capacity&&await db.Set<CommunityMember>().CountAsync(m=>m.GroupId==id&&m.State=="approved",ct)>r.Capacity)return Changed();
        g.Name=r.Name.Trim();g.Description=r.Description.Trim();g.Capacity=r.Capacity;g.RequiresApproval=r.RequiresApproval;if(g.State!="suspended")g.State="pending";g.UpdatedAt=DateTimeOffset.UtcNow;await db.SaveChangesAsync(ct);return Ok(await GroupView(g,ct));
    },ct);
    [HttpPost("groups/{id}/membership")]
    public Task<IActionResult> Membership(string id,EngagementMembership r,CancellationToken ct)=>Write(r.RequestId,"group.membership","group:"+id,r,async()=>{
        if(id=="public")return BadRequest();var g=await db.Set<CommunityGroup>().SingleOrDefaultAsync(g=>g.Id==id,ct);if(g is null)return NotFound();if(Rev(g.Revision)!=r.Revision)return Changed();
        var member=await db.Set<CommunityMember>().SingleOrDefaultAsync(m=>m.GroupId==id&&m.UserId==Actor,ct);
        if(r.Joined){if(!await PublicGroups().AnyAsync(x=>x.Id==id,ct))return NotFound();if(member is null){if(!g.RequiresApproval&&await db.Set<CommunityMember>().CountAsync(m=>m.GroupId==id&&m.State=="approved",ct)>=g.Capacity)return Changed();db.Add(new CommunityMember{GroupId=id,UserId=Actor,State=g.RequiresApproval?"pending":"approved",JoinedAt=DateTimeOffset.UtcNow});}}
        else {if(g.OwnerId==Actor)return Conflict(new{message="Chủ nhóm không thể rời nhóm của mình."});if(member is null&&!await PublicGroups().AnyAsync(x=>x.Id==id,ct))return NotFound();if(member!=null)db.Remove(member);}
        g.UpdatedAt=DateTimeOffset.UtcNow;db.Entry(g).Property(x=>x.UpdatedAt).IsModified=true;await db.SaveChangesAsync(ct);return Ok(await GroupView(g,ct));
    },ct);
    [HttpPost("admin/groups/{id}/review"),Authorize(Roles="admin")]
    public Task<IActionResult> ReviewGroup(string id,EngagementGroupReview r,CancellationToken ct)=>Write(r.RequestId,"group.review","group:"+id,r,async()=>{
        if(id=="public"||!Length(r.Reason,5,300)||!new[]{"approved","suspended","rejected"}.Contains(r.State))return BadRequest();var g=await db.Set<CommunityGroup>().SingleOrDefaultAsync(g=>g.Id==id,ct);if(g is null)return NotFound();if(Rev(g.Revision)!=r.Revision)return Changed();g.State=r.State;g.Reason=r.Reason.Trim();g.UpdatedAt=DateTimeOffset.UtcNow;await db.SaveChangesAsync(ct);return Ok(await GroupView(g,ct));
    },ct);
    IQueryable<CommunityPost> VisiblePosts()=>db.Set<CommunityPost>().Where(p=>!p.Hidden&&!p.Deleted&&db.Users.Any(u=>u.Id==p.AuthorId&&u.Active)&&(p.GroupId=="public"||PublicGroups().Any(g=>g.Id==p.GroupId)));
    async Task<object> PostView(CommunityPost p,CancellationToken ct)=>new{p.Id,p.GroupId,groupName=p.GroupId=="public"?"Cộng đồng SportMatch":await db.Set<CommunityGroup>().Where(g=>g.Id==p.GroupId).Select(g=>g.Name).SingleAsync(ct),authorName=await db.Users.Where(u=>u.Id==p.AuthorId).Select(u=>u.DisplayName).SingleAsync(ct),p.Message,p.CreatedAt,p.Hidden,p.Deleted,reason=p.AuthorId==Actor||Admin?p.Reason:null,revision=Rev(p.Revision),canEdit=p.AuthorId==Actor&&!p.Deleted,canDelete=p.AuthorId==Actor&&!p.Deleted};
    [HttpGet("posts"),AllowAnonymous]
    public Task<IActionResult> Posts([FromQuery]string group="public",[FromQuery]int page=1,[FromQuery]string search="",[FromQuery]bool mine=false,CancellationToken ct=default)
    {
        if(group.Length>80)return Task.FromResult<IActionResult>(BadRequest());if(mine&&Actor==Guid.Empty)return Task.FromResult<IActionResult>(Unauthorized());
        var q=mine?db.Set<CommunityPost>().Where(p=>p.AuthorId==Actor&&!p.Deleted):VisiblePosts();q=q.Where(p=>p.GroupId==group);return PostList(q,page,search,ct);
    }
    [HttpGet("posts/{id:guid}"),AllowAnonymous]
    public async Task<IActionResult> PostDetail(Guid id,CancellationToken ct){var p=await db.Set<CommunityPost>().AsNoTracking().SingleOrDefaultAsync(p=>p.Id==id&&(Admin||p.AuthorId==Actor||VisiblePosts().Any(v=>v.Id==p.Id)),ct);return p is null?NotFound():Ok(await PostView(p,ct));}
    [HttpGet("admin/posts"),Authorize(Roles="admin")]
    public Task<IActionResult> AdminPosts([FromQuery]string state="all",[FromQuery]int page=1,[FromQuery]string search="",CancellationToken ct=default)=>!new[]{"all","visible","hidden","deleted"}.Contains(state)?Task.FromResult<IActionResult>(BadRequest()):PostList(db.Set<CommunityPost>().Where(p=>state=="all"||state=="hidden"&&p.Hidden||state=="deleted"&&p.Deleted||state=="visible"&&!p.Hidden&&!p.Deleted),page,search,ct);
    async Task<IActionResult> PostList(IQueryable<CommunityPost> q,int page,string search,CancellationToken ct)
    {
        if(!Page(page,search))return BadRequest();q=q.Where(p=>EF.Functions.Collate(p.Message,"Latin1_General_100_CI_AI").Contains(search));var total=await q.CountAsync(ct);var rows=await q.AsNoTracking().OrderByDescending(p=>p.CreatedAt).ThenBy(p=>p.Id).Skip((page-1)*20).Take(20).ToListAsync(ct);var items=new List<object>();foreach(var p in rows)items.Add(await PostView(p,ct));return Ok(new{items,total});
    }
    async Task<bool> CanPost(string group,CancellationToken ct)
    {
        if(group=="public")return true;await Lock(db,"group:"+group,ct);return await PublicGroups().AnyAsync(g=>g.Id==group,ct)&&await db.Set<CommunityMember>().AnyAsync(m=>m.GroupId==group&&m.UserId==Actor&&m.State=="approved",ct);
    }
    [HttpPost("posts")]
    public Task<IActionResult> CreatePost(EngagementPostRequest r,CancellationToken ct)=>Write(r.RequestId,"post.create","post:"+r.RequestId,r,async()=>{
        if(!Length(r.Message,10,1000)||!Length(r.GroupId,1,80))return BadRequest();if(!await CanPost(r.GroupId,ct))return NotFound();var p=new CommunityPost{Id=r.RequestId,AuthorId=Actor,GroupId=r.GroupId,Message=r.Message.Trim(),CreatedAt=DateTimeOffset.UtcNow,UpdatedAt=DateTimeOffset.UtcNow};db.Add(p);await db.SaveChangesAsync(ct);return Ok(await PostView(p,ct));
    },ct);
    [HttpPut("posts/{id:guid}")]
    public Task<IActionResult> UpdatePost(Guid id,EngagementPostRequest r,CancellationToken ct)=>Write(r.RequestId,"post.update","post:"+id,r,async()=>{
        if(!Length(r.Message,10,1000))return BadRequest();var p=await db.Set<CommunityPost>().SingleOrDefaultAsync(p=>p.Id==id&&p.AuthorId==Actor,ct);if(p is null)return NotFound();if(p.Deleted||Rev(p.Revision)!=r.Revision||p.GroupId!=r.GroupId)return Changed();if(!await CanPost(p.GroupId,ct))return NotFound();p.Message=r.Message.Trim();p.UpdatedAt=DateTimeOffset.UtcNow;await db.SaveChangesAsync(ct);return Ok(await PostView(p,ct));
    },ct);
    [HttpPost("posts/{id:guid}/delete")]
    public Task<IActionResult> DeletePost(Guid id,EngagementRevision r,CancellationToken ct)=>Write(r.RequestId,"post.delete","post:"+id,r,async()=>{
        var p=await db.Set<CommunityPost>().SingleOrDefaultAsync(p=>p.Id==id&&p.AuthorId==Actor,ct);if(p is null)return NotFound();if(Rev(p.Revision)!=r.Revision||p.Deleted)return Changed();p.Deleted=true;p.UpdatedAt=DateTimeOffset.UtcNow;await db.SaveChangesAsync(ct);return Ok(await PostView(p,ct));
    },ct);
    [HttpPost("admin/posts/{id:guid}/moderate"),Authorize(Roles="admin")]
    public Task<IActionResult> ModeratePost(Guid id,EngagementModeration r,CancellationToken ct)=>Write(r.RequestId,"post.moderate","post:"+id,r,async()=>{
        if(!Length(r.Reason,5,300))return BadRequest();var p=await db.Set<CommunityPost>().SingleOrDefaultAsync(p=>p.Id==id,ct);if(p is null)return NotFound();if(Rev(p.Revision)!=r.Revision)return Changed();p.Hidden=r.Hidden;p.Reason=r.Reason.Trim();p.UpdatedAt=DateTimeOffset.UtcNow;await db.SaveChangesAsync(ct);return Ok(await PostView(p,ct));
    },ct);
}




