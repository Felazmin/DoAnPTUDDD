using System.Security.Claims;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

[ApiController,Route("api/vouchers"),Authorize]
public sealed class VouchersController(SportMatchDbContext db):ControllerBase
{
    Guid Actor=>Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    bool Admin=>User.IsInRole("admin");
    IQueryable<BookingVoucherCampaign> Managed()=>db.Set<BookingVoucherCampaign>().Where(v=>Admin||v.OwnerId==Actor);
    IQueryable<BookingVoucherCampaign> Public()=>db.Set<BookingVoucherCampaign>().Where(v=>v.Active&&v.FromDate<=VoucherRules.Today&&v.ToDate>=VoucherRules.Today&&db.Users.Any(u=>u.Id==v.IssuerId&&u.Active)&&db.Venues.Any(x=>x.Active&&x.HasPublished&&!x.AdminSuspended&&db.Users.Any(u=>u.Id==x.OwnerId&&u.Active)&&(v.OwnerId==null||x.OwnerId==v.OwnerId)&&(v.VenueId==null||x.Id==v.VenueId)&&(v.Sport==""||x.Sport==v.Sport)));
    async Task<object> View(BookingVoucherCampaign v,bool manage,CancellationToken ct) {
        var uses=db.Set<BookingVoucherUse>().Where(u=>u.CampaignId==v.Id&&u.ReleasedAt==null);
        var used=await uses.CountAsync(ct);var mine=await uses.CountAsync(u=>u.CustomerId==Actor,ct);
        return new {v.Id,v.Code,v.Title,v.VenueId,v.Sport,v.Kind,v.Value,v.MaxDiscount,v.Minimum,v.FromDate,v.ToDate,v.TotalLimit,v.PerCustomerLimit,v.Active,
            used,remaining=Math.Max(0,v.TotalLimit-used),myUsed=mine,myRemaining=Math.Max(0,v.PerCustomerLimit-mine),
            scope=v.VenueId is not null?await db.Venues.Where(x=>x.Id==v.VenueId).Select(x=>x.Name).SingleAsync(ct):v.OwnerId is not null?"Các cơ sở của chủ sân phát hành":"Toàn hệ thống",
            canManage=manage,ownerIssued=v.OwnerId!=null,revision=VoucherRules.Rev(v.Revision),serverDate=VoucherRules.Today};
    }
    [HttpGet,Authorize(Roles="customer,owner,admin")]
    public async Task<IActionResult> List([FromQuery]int page=1,[FromQuery]string search="",[FromQuery]string? venueId=null,CancellationToken ct=default) {
        if(page<1||page>10000||search.Length>120)return BadRequest();
        var q=Public().AsNoTracking();if(search.Trim().Length>0)q=q.Where(v=>v.Code.Contains(search.Trim())||v.Title.Contains(search.Trim()));
        if(venueId is not null){var venue=await db.Venues.AsNoTracking().SingleOrDefaultAsync(v=>v.Id==venueId,ct);if(venue is null)return NotFound();q=q.Where(v=>(v.OwnerId==null||v.OwnerId==venue.OwnerId)&&(v.VenueId==null||v.VenueId==venue.Id)&&(v.Sport==""||v.Sport==venue.Sport));}
        var total=await q.CountAsync(ct);var rows=await q.OrderBy(v=>v.ToDate).ThenBy(v=>v.Code).Skip((page-1)*20).Take(20).ToListAsync(ct);
        var items=new List<object>();foreach(var row in rows)items.Add(await View(row,false,ct));return Ok(new{total,items});
    }
    [HttpGet("manage"),Authorize(Roles="owner,admin")]
    public async Task<IActionResult> Manage([FromQuery]int page=1,[FromQuery]string search="",CancellationToken ct=default) {
        if(page<1||page>10000||search.Length>120)return BadRequest();var q=Managed().AsNoTracking();if(search.Trim().Length>0)q=q.Where(v=>v.Code.Contains(search.Trim())||v.Title.Contains(search.Trim()));
        var total=await q.CountAsync(ct);var rows=await q.OrderByDescending(v=>v.CreatedAt).ThenBy(v=>v.Id).Skip((page-1)*20).Take(20).ToListAsync(ct);var items=new List<object>();foreach(var row in rows)items.Add(await View(row,true,ct));return Ok(new{total,items});
    }
    [HttpPost,Authorize(Roles="owner,admin")]
    public async Task<IActionResult> Create(VoucherSaveRequest r,CancellationToken ct)=>await Save(null,r,ct);
    [HttpPut("{id:guid}"),Authorize(Roles="owner,admin")]
    public async Task<IActionResult> Update(Guid id,VoucherSaveRequest r,CancellationToken ct)=>await Save(id,r,ct);
    async Task<IActionResult> Save(Guid? id,VoucherSaveRequest r,CancellationToken ct) {
        var invalid=VoucherRules.Invalid(r);if(invalid is not null)return BadRequest(new{message=invalid});
        var code=VoucherRules.Normalize(r.Code);var venueId=string.IsNullOrWhiteSpace(r.VenueId)?null:r.VenueId.Trim();
        if(venueId is not null&&!await db.Venues.AnyAsync(v=>v.Id==venueId&&(Admin||v.OwnerId==Actor),ct))return BadRequest(new{message="Chọn cơ sở thuộc quyền quản lý."});
        await using var tx=await db.Database.BeginTransactionAsync(ct);await VoucherRules.Lock(db,code,ct);
        var hash=SocialRules.Hash(new{actor=Actor,code,title=r.Title.Trim(),venueId,sport=r.Sport.Trim(),r.Kind,r.Value,r.MaxDiscount,r.Minimum,r.FromDate,r.ToDate,r.TotalLimit,r.PerCustomerLimit,r.Active});
        BookingVoucherCampaign v;
        if(id is null){
            var old=await db.Set<BookingVoucherCampaign>().SingleOrDefaultAsync(v=>v.Id==r.RequestId,ct);
            if(old is not null)return old.IssuerId==Actor&&old.CreateHash==hash?Ok(await View(old,true,ct)):Conflict(new{message="Mã yêu cầu đã được dùng cho nội dung khác."});
            if(await db.Set<BookingVoucherCampaign>().AnyAsync(v=>v.Code==code,ct))return Conflict(new{message="Mã ưu đãi đã tồn tại. Chọn mã khác."});
            v=new BookingVoucherCampaign{Id=r.RequestId,IssuerId=Actor,OwnerId=Admin?null:Actor,Code=code,CreatedAt=DateTimeOffset.UtcNow,CreateHash=hash};db.Add(v);
        } else {
            var current=await Managed().SingleOrDefaultAsync(v=>v.Id==id,ct);if(current is null)return NotFound();v=current;
            if(v.Code!=code)return BadRequest(new{message="Không đổi mã định danh sau khi tạo. Có thể sửa điều kiện hoặc tạm ngưng mã."});
            if(v.LastRequestId==r.RequestId)return v.LastRequestHash==hash?Ok(await View(v,true,ct)):Conflict(new{message="Mã yêu cầu đã được dùng."});
            if(VoucherRules.Rev(v.Revision)!=r.Revision)return Conflict(new{message="Ưu đãi đã thay đổi ở thiết bị khác. Hãy tải lại."});
            var uses=db.Set<BookingVoucherUse>().Where(x=>x.CampaignId==v.Id&&x.ReleasedAt==null);
            if(await uses.CountAsync(ct)>r.TotalLimit||await uses.GroupBy(x=>x.CustomerId).AnyAsync(g=>g.Count()>r.PerCustomerLimit,ct))return BadRequest(new{message="Giới hạn mới không được thấp hơn lượt đã sử dụng."});
        }
        if(v.OwnerId is Guid owner&&venueId is not null&&!await db.Venues.AnyAsync(x=>x.Id==venueId&&x.OwnerId==owner,ct))return BadRequest(new{message="Mã của chủ sân chỉ áp dụng cho cơ sở của chủ sân đó."});
        v.Title=r.Title.Trim();v.VenueId=venueId;v.Sport=r.Sport.Trim();v.Kind=r.Kind;v.Value=r.Value;v.MaxDiscount=r.MaxDiscount;v.Minimum=r.Minimum;v.FromDate=r.FromDate;v.ToDate=r.ToDate;v.TotalLimit=r.TotalLimit;v.PerCustomerLimit=r.PerCustomerLimit;v.Active=r.Active;v.UpdatedAt=DateTimeOffset.UtcNow;v.UpdatedBy=Actor;v.LastRequestId=r.RequestId;v.LastRequestHash=hash;
        await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);return Ok(await View(v,true,ct));
    }
    [HttpPost("quote"),Authorize(Roles="customer")]
    public async Task<IActionResult> Quote(VoucherQuoteRequest r,CancellationToken ct) {
        var c=await db.Courts.AsNoTracking().SingleOrDefaultAsync(c=>c.Id==r.CourtId&&c.Active,ct);if(c is null)return NotFound();
        var v=await db.Venues.AsNoTracking().SingleAsync(v=>v.Id==c.VenueId,ct);
        var now=DateTimeOffset.UtcNow.ToOffset(TimeSpan.FromHours(7));
        if(!v.Active||!v.HasPublished||v.AdminSuspended||!await db.Users.AnyAsync(u=>u.Id==v.OwnerId&&u.Active,ct)||r.Date<VoucherRules.Today||r.Date>VoucherRules.Today.AddDays(30)||r.StartHour<v.OpenHour||r.StartHour+r.Hours>v.CloseHour||r.Date.ToDateTime(new TimeOnly(r.StartHour,0))<=now.DateTime)return BadRequest(new{message="Chọn giờ chơi tương lai trong giờ mở cửa, tối đa 30 ngày."});
        var bands=await db.PriceBands.AsNoTracking().Where(p=>p.CourtId==c.Id).ToListAsync(ct);var rates=Enumerable.Range(r.StartHour,r.Hours).Select(h=>VenueWrites.Rate(c,bands,r.Date,h)).ToArray();var subtotal=rates.Sum();
        var campaign=await db.Set<BookingVoucherCampaign>().AsNoTracking().SingleOrDefaultAsync(x=>x.Code==VoucherRules.Normalize(r.Code),ct);
        var error=await VoucherRules.Unavailable(db,campaign,Actor,v,subtotal,ct);if(error is not null)return BadRequest(new{message=error,code="voucher_unavailable"});
        var discount=VoucherRules.Discount(campaign!,subtotal);return Ok(new{code=campaign!.Code,title=campaign.Title,subtotal,discount,total=subtotal-discount,revision=VoucherRules.Rev(campaign.Revision),hourlyRates=rates});
    }
}
