using System.Security.Claims;
using System.Text.Json;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed record EngagementReviewRequest(Guid RequestId, Guid BookingId, int Stars, string Message);
public sealed record EngagementModeration(Guid RequestId, string Revision, bool Hidden, string Reason);
public sealed record EngagementPostRequest(Guid RequestId, string GroupId, string Message, string? Revision = null);
public sealed record EngagementRevision(Guid RequestId, string Revision);
public sealed record EngagementGroupRequest(Guid RequestId, string Name, string Description, int Capacity, string? Revision = null, bool RequiresApproval = false);
public sealed record EngagementMembership(Guid RequestId, string Revision, bool Joined);
public sealed record EngagementGroupReview(Guid RequestId, string Revision, string State, string Reason);
public sealed record EngagementTicketRequest(Guid RequestId, string Subject, string Message, string ReferenceKind = "none", Guid? ReferenceId = null);
public sealed record EngagementReply(Guid RequestId, string Revision, string Message);
public sealed record EngagementTicketState(Guid RequestId, string Revision, bool Closed, string Note);

[ApiController, Route("api/engagement"), Authorize]
public sealed partial class EngagementController(SportMatchDbContext db) : ControllerBase
{
    Guid Actor => Guid.TryParse(User.FindFirstValue(ClaimTypes.NameIdentifier), out var id) ? id : Guid.Empty;
    bool Admin => User.IsInRole("admin");
    static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);
    static string Rev(byte[] revision) => Convert.ToBase64String(revision);
    static bool Length(string? s,int min,int max) => s is not null && s.Trim().Length >= min && s.Trim().Length <= max;
    static bool Page(int page,string? search) => page is >=1 and <=10000 && (search?.Length ?? 0)<=100;
    IActionResult Changed() => Conflict(new {message="Dữ liệu hoặc mã yêu cầu đã thay đổi. Vui lòng tải lại.",code="conflict"});
    static Task Lock(SportMatchDbContext db,string resource,CancellationToken ct) => db.Database.ExecuteSqlInterpolatedAsync($"DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource={"SportMatch:engagement:"+resource},@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000; IF @r<0 THROW 51007,'Engagement busy. Retry.',1;",ct);
    // Lock order: global request UUID, actor permission lock, actor row, target, venue/group.
    async Task<IActionResult> Write(Guid requestId,string operation,string target,object input,Func<Task<IActionResult>> action,CancellationToken ct)
    {
        if(requestId==Guid.Empty) return BadRequest(new{message="RequestId phải là UUID khác rỗng."});
        await using var tx=await db.Database.BeginTransactionAsync(ct);
        await Lock(db,"request:"+requestId,ct);
        await StaffAccess.LockAsync(db,Actor,ct);
        var actor=await db.Users.FromSqlInterpolated($"SELECT * FROM [Users] WITH (UPDLOCK,HOLDLOCK) WHERE [Id]={Actor}").SingleOrDefaultAsync(ct);
        if(actor is null || !actor.Active || actor.Role!=User.FindFirstValue(ClaimTypes.Role) || actor.SecurityVersion!=int.Parse(User.FindFirstValue("auth_version")??"0"))return Unauthorized();
        var hash=SocialRules.Hash(input);
        var old=await db.Set<EngagementAction>().AsNoTracking().SingleOrDefaultAsync(x=>x.Id==requestId,ct);
        if(old is not null) return old.ActorId==Actor && old.Operation==operation && old.Target==target && old.Hash==hash ? Content(old.ResponseJson,"application/json") : Changed();
        await Lock(db,target,ct);
        var result=await action();
        if(result is not OkObjectResult ok)return result;
        var response=JsonSerializer.Serialize(ok.Value,Json);
        db.Set<EngagementAction>().Add(new(){Id=requestId,ActorId=Actor,Operation=operation,Target=target,Hash=hash,RequestJson=JsonSerializer.Serialize(input,Json),ResponseJson=response,CreatedAt=DateTimeOffset.UtcNow});
        await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);return Content(response,"application/json");
    }
    IQueryable<Venue> PublishedVenues()=>db.Venues.Where(v=>v.Active&&v.HasPublished&&!v.AdminSuspended&&db.Users.Any(u=>u.Id==v.OwnerId&&u.Active));
    IQueryable<CommunityGroup> PublicGroups()=>db.Set<CommunityGroup>().Where(g=>g.State=="approved"&&db.Users.Any(u=>u.Id==g.OwnerId&&u.Active));
    IQueryable<EngagementReview> PublicReviews()=>db.Set<EngagementReview>().Where(r=>!r.Hidden&&db.Users.Any(u=>u.Id==r.AuthorId&&u.Active)&&PublishedVenues().Any(v=>v.Id==r.VenueId));
    async Task<object> ReviewView(EngagementReview r,CancellationToken ct)
    {
        var privateView=Actor==r.AuthorId||Admin;
        return new {r.Id,bookingId=privateView?(Guid?)r.BookingId:null,r.VenueId,venueName=await db.Venues.Where(v=>v.Id==r.VenueId).Select(v=>v.Name).SingleAsync(ct),authorName=await db.Users.Where(u=>u.Id==r.AuthorId).Select(u=>u.DisplayName).SingleAsync(ct),r.Stars,r.Message,r.CreatedAt,r.Hidden,reason=privateView?r.Reason:null,revision=Rev(r.Revision)};
    }
    static DateTimeOffset Start(Booking b)=>new(b.Date.ToDateTime(TimeOnly.MinValue).AddHours(b.StartHour),TimeSpan.FromHours(7));
    IQueryable<Booking> ReviewableBookings()
    {
        var local=DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7));var date=DateOnly.FromDateTime(local.DateTime);var hour=local.TimeOfDay.TotalHours;
        return db.Bookings.Where(b=>b.CustomerId==Actor&&b.Attendance=="completed"&&b.PaidAt!=null&&b.CancelledAt==null&&b.CancellationState!="requested"&&(b.Date<date||b.Date==date&&b.StartHour+b.Hours<=hour)&&!db.Set<EngagementReview>().Any(r=>r.BookingId==b.Id));
    }
    [HttpGet("reviews"),AllowAnonymous]
    public async Task<IActionResult> Reviews([FromQuery]string venue="",[FromQuery]int page=1,[FromQuery]string search="",CancellationToken ct=default)
    {
        if(!Page(page,search)||venue.Length>80)return BadRequest();
        var visible=PublicReviews().Where(r=>venue==""||r.VenueId==venue);
        var count=await visible.CountAsync(ct);var average=await visible.Select(r=>(double?)r.Stars).AverageAsync(ct);
        var q=visible.Where(r=>EF.Functions.Collate(r.Message,"Latin1_General_100_CI_AI").Contains(search));
        var total=await q.CountAsync(ct);var rows=await q.AsNoTracking().OrderByDescending(r=>r.CreatedAt).ThenBy(r=>r.Id).Skip((page-1)*20).Take(20).ToListAsync(ct);
        var items=new List<object>();foreach(var r in rows)items.Add(await ReviewView(r,ct));return Ok(new{items,total,average,count});
    }
    [HttpGet("reviewable")]
    public async Task<IActionResult> Reviewable([FromQuery]int page=1,CancellationToken ct=default)
    {
        if(!Page(page,""))return BadRequest();var q=ReviewableBookings();var total=await q.CountAsync(ct);
        var rows=await q.AsNoTracking().OrderByDescending(b=>b.Date).ThenByDescending(b=>b.StartHour).ThenBy(b=>b.Id).Skip((page-1)*20).Take(20).ToListAsync(ct);
        var items=new List<object>();foreach(var b in rows){var venueRow=await (from c in db.Courts join v in db.Venues on c.VenueId equals v.Id where c.Id==b.CourtId select new{v.Id,v.Name}).SingleAsync(ct);items.Add(new{b.Id,venueId=venueRow.Id,venueName=venueRow.Name,start=Start(b),end=Start(b).AddHours(b.Hours)});}return Ok(new{items,total});
    }
    [HttpGet("own-reviews")]
    public Task<IActionResult> OwnReviews([FromQuery]int page=1,CancellationToken ct=default)=>ReviewList(db.Set<EngagementReview>().Where(r=>r.AuthorId==Actor),page,"",ct);
    async Task<IActionResult> ReviewList(IQueryable<EngagementReview> q,int page,string search,CancellationToken ct)
    {
        if(!Page(page,search))return BadRequest();q=q.Where(r=>EF.Functions.Collate(r.Message,"Latin1_General_100_CI_AI").Contains(search));var total=await q.CountAsync(ct);var rows=await q.AsNoTracking().OrderByDescending(r=>r.CreatedAt).ThenBy(r=>r.Id).Skip((page-1)*20).Take(20).ToListAsync(ct);var items=new List<object>();foreach(var r in rows)items.Add(await ReviewView(r,ct));return Ok(new{items,total});
    }
    [HttpPost("reviews")]
    public Task<IActionResult> CreateReview(EngagementReviewRequest r,CancellationToken ct)=>Write(r.RequestId,"review.create","booking:"+r.BookingId,r,async()=>{
        if(r.Stars is <1 or >5||!Length(r.Message,10,1000))return BadRequest();
        var b=await db.Bookings.AsNoTracking().SingleOrDefaultAsync(b=>b.Id==r.BookingId&&b.CustomerId==Actor,ct);if(b is null)return NotFound();
        var venueId=await db.Courts.Where(c=>c.Id==b.CourtId).Select(c=>c.VenueId).SingleAsync(ct);await VenueWrites.LockAsync(db,venueId,ct);
        b=await db.Bookings.AsNoTracking().SingleAsync(b=>b.Id==r.BookingId,ct);
        if(b.Attendance!="completed"||b.PaidAt is null||b.CancelledAt!=null||b.CancellationState=="requested"||Start(b).AddHours(b.Hours)>DateTimeOffset.UtcNow||await db.Set<EngagementReview>().AnyAsync(x=>x.BookingId==b.Id,ct))return Changed();
        var row=new EngagementReview{Id=r.RequestId,BookingId=b.Id,AuthorId=Actor,VenueId=venueId,Stars=r.Stars,Message=r.Message.Trim(),CreatedAt=DateTimeOffset.UtcNow};db.Add(row);await db.SaveChangesAsync(ct);return Ok(await ReviewView(row,ct));
    },ct);
    [HttpGet("admin/reviews"),Authorize(Roles="admin")]
    public Task<IActionResult> AdminReviews([FromQuery]string state="all",[FromQuery]int page=1,[FromQuery]string search="",CancellationToken ct=default)=>!new[]{"all","visible","hidden"}.Contains(state)?Task.FromResult<IActionResult>(BadRequest()):ReviewList(db.Set<EngagementReview>().Where(r=>state=="all"||r.Hidden==(state=="hidden")),page,search,ct);
    [HttpPost("admin/reviews/{id:guid}/moderate"),Authorize(Roles="admin")]
    public Task<IActionResult> ModerateReview(Guid id,EngagementModeration r,CancellationToken ct)=>Write(r.RequestId,"review.moderate","review:"+id,r,async()=>{
        if(!Length(r.Reason,5,300))return BadRequest();var row=await db.Set<EngagementReview>().SingleOrDefaultAsync(x=>x.Id==id,ct);if(row is null)return NotFound();if(Rev(row.Revision)!=r.Revision)return Changed();row.Hidden=r.Hidden;row.Reason=r.Reason.Trim();row.UpdatedAt=DateTimeOffset.UtcNow;await db.SaveChangesAsync(ct);return Ok(await ReviewView(row,ct));
    },ct);
}



