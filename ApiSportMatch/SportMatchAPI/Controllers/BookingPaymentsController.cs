using System.ComponentModel.DataAnnotations;
using System.Security.Claims;
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed record BankAccountRequest([Required,StringLength(80,MinimumLength=2)]string Bank,
    [Required,StringLength(100,MinimumLength=2)]string Holder,
    [Required,RegularExpression("^[0-9]{6,30}$")]string Account,bool Enabled,[StringLength(64)]string Revision="");
public sealed record BookingPaymentReview(Guid RequestId,[Required,StringLength(64)]string Revision,
    bool Approve,[Required,StringLength(300,MinimumLength=5)]string Note);

[ApiController,Route("api"),Authorize]
public sealed class BookingPaymentsController(SportMatchDbContext db,BookingProofStore storage):ControllerBase
{
    Guid Actor=>Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    bool Customer=>User.IsInRole("customer");
    IQueryable<Booking> Visible()=> db.Bookings.Where(b=>Customer ? b.CustomerId==Actor :
        db.Courts.Any(c=>c.Id==b.CourtId && (User.IsInRole("owner") ? db.Venues.Any(v=>v.Id==c.VenueId&&v.OwnerId==Actor) :
        User.IsInRole("employee") && StaffAccess.Venues(db,Actor,"onsite").Contains(c.VenueId))));
    static string Rev(byte[] bytes)=>Convert.ToBase64String(bytes);
    IActionResult Changed()=>Conflict(new{message="Thông tin thanh toán đã thay đổi. Cập nhật lịch trước khi tiếp tục."});
    static object BankView(OwnerBankAccount? a)=>new{bank=a?.Bank??"",holder=a?.Holder??"",account=a?.Account??"",enabled=a?.Enabled??false,revision=a is null?"":Rev(a.Revision)};

    [HttpGet("owner/bank-account"),Authorize(Roles="owner")]
    public async Task<IActionResult> Bank(CancellationToken ct)=>Ok(BankView(await db.Set<OwnerBankAccount>().AsNoTracking().SingleOrDefaultAsync(x=>x.OwnerId==Actor,ct)));

    [HttpPut("owner/bank-account"),Authorize(Roles="owner")]
    public async Task<IActionResult> SaveBank(BankAccountRequest r,CancellationToken ct) {
        if(r.Bank.Trim().Length<2||r.Holder.Trim().Length<2||!Regex.IsMatch(r.Account,"^[0-9]{6,30}$"))return BadRequest();
        await using var tx=await db.Database.BeginTransactionAsync(ct);await BookingPaymentModels.BankLock(db,Actor,ct);
        var a=await db.Set<OwnerBankAccount>().SingleOrDefaultAsync(x=>x.OwnerId==Actor,ct);
        if((a is null?"":Rev(a.Revision))!=r.Revision)return Changed();
        if(a is null){a=new OwnerBankAccount{OwnerId=Actor};db.Add(a);}
        a.Bank=r.Bank.Trim();a.Holder=r.Holder.Trim();a.Account=r.Account;a.Enabled=r.Enabled;
        await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);return Ok(BankView(a));
    }

    [HttpGet("venues/{id}/payment-options"),Authorize(Roles="customer,owner")]
    public async Task<IActionResult> Options(string id,CancellationToken ct) {
        var v=await db.Venues.AsNoTracking().SingleOrDefaultAsync(v=>v.Id==id&&v.Active&&v.HasPublished&&!v.AdminSuspended&&db.Users.Any(u=>u.Id==v.OwnerId&&u.Active),ct);
        if(v is null)return NotFound();
        var a=await db.Set<OwnerBankAccount>().AsNoTracking().SingleOrDefaultAsync(a=>a.OwnerId==v.OwnerId&&a.Enabled,ct);
        return Ok(new{onsite=true,transfer=a is not null,bankAccount=a is null?null:BankView(a)});
    }

    [HttpPost("bookings/{id:guid}/proof"),Authorize(Roles="customer"),EnableRateLimiting("upload"),RequestSizeLimit(5500000),RequestFormLimits(MultipartBodyLengthLimit=5500000)]
    public async Task<IActionResult> Upload(Guid id,[FromForm]UploadMediaRequest r,CancellationToken ct) {
        if(r.RequestId==Guid.Empty||Request.Form.Files.Count!=1||r.File.Length<1||r.File.Length>MediaValidation.ImageLimit)return BadRequest(new{message="Chọn một ảnh JPG/PNG tối đa 5 MB."});
        var hint=await Visible().AsNoTracking().SingleOrDefaultAsync(b=>b.Id==id,ct);if(hint is null)return NotFound();
        var venue=await db.Courts.Where(c=>c.Id==hint.CourtId).Select(c=>c.VenueId).SingleAsync(ct);
        byte[] bytes;string mime,name;
        try {using var m=new MemoryStream();await r.File.CopyToAsync(m,ct);bytes=m.ToArray();(mime,name)=MediaValidation.Check(bytes,r.File.FileName,"avatar");}
        catch(InvalidDataException e){return BadRequest(new{message=e.Message});}
        await using var tx=await db.Database.BeginTransactionAsync(ct);await VenueWrites.LockAsync(db,venue,ct);
        await db.Database.ExecuteSqlInterpolatedAsync($"DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource={"SportMatch:booking-proof:"+r.RequestId},@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000; IF @r<0 THROW 51013,'Proof busy.',1;",ct);
        var b=await Visible().SingleAsync(b=>b.Id==id,ct);var hash=MediaValidation.Hash(bytes);
        var old=await db.Set<BookingProof>().SingleOrDefaultAsync(f=>f.Id==r.RequestId,ct);
        if(old is not null)return old.BookingId==id&&old.Hash==hash&&old.FileName==name?Ok(new{saved=true}):Changed();
        var p=await db.Set<BookingTransfer>().SingleOrDefaultAsync(p=>p.BookingId==id,ct);
        if(p is null||!BookingPaymentModels.Open(b)||Rev(b.Revision)!=r.Revision||p.State is not ("awaiting_proof" or "rejected"))return Changed();
        if(await db.Set<BookingProof>().CountAsync(f=>f.BookingId==id,ct)>=10)return BadRequest(new{message="Mỗi lịch tối đa 10 lần gửi minh chứng. Hãy liên hệ chủ sân để được hỗ trợ."});
        try {
            await using(var existing=storage.Open(r.RequestId)) {
                if(existing is not null){using var m=new MemoryStream();await existing.CopyToAsync(m,ct);if(MediaValidation.Hash(m.ToArray())!=hash)return Changed();}
                else await storage.Save(r.RequestId,bytes,ct);
            }
            db.Add(new BookingProof{Id=r.RequestId,BookingId=id,FileName=name,ContentType=mime,Hash=hash,Size=bytes.Length,CreatedAt=DateTimeOffset.UtcNow});
            p.State="pending";p.CurrentProofId=r.RequestId;p.ReviewNote="";BookingPaymentModels.Touch(db,b);
            var owner=await db.Venues.Where(v=>v.Id==venue).Select(v=>v.OwnerId).SingleAsync(ct);
            CommunicationNotices.Add(db,owner,"booking.proof:"+r.RequestId,"booking.proof","booking",id.ToString(),"Minh chứng thanh toán mới","Khách hàng vừa gửi minh chứng chuyển khoản cho lịch đặt sân.");
            CommunicationNotices.Add(db,b.CustomerId,"booking.proof:"+r.RequestId,"booking.proof","booking",id.ToString(),"Đã gửi minh chứng","Minh chứng đang chờ chủ sân kiểm tra. Lịch chưa được xác nhận thanh toán.");
            await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);
        } catch(IOException){return StatusCode(503,new{message="Chưa xác nhận được kết quả gửi. Giữ nguyên ảnh và thử lại cùng yêu cầu."});}
        return Ok(new{saved=true});
    }

    [HttpGet("booking-proofs/{id:guid}"),Authorize(Roles="customer,owner,employee")]
    public async Task<IActionResult> Read(Guid id,CancellationToken ct) {
        var f=await db.Set<BookingProof>().AsNoTracking().SingleOrDefaultAsync(f=>f.Id==id,ct);
        if(f is null||!await Visible().AnyAsync(b=>b.Id==f.BookingId,ct))return NotFound();
        var stream=storage.Open(id);if(stream is null)return NotFound();
        Response.Headers.CacheControl="no-store";Response.Headers.XContentTypeOptions="nosniff";
        return File(stream,f.ContentType,enableRangeProcessing:true);
    }

    [HttpPost("bookings/{id:guid}/payment-review"),Authorize(Roles="owner,employee")]
    public async Task<IActionResult> Review(Guid id,BookingPaymentReview r,CancellationToken ct) {
        if(r.RequestId==Guid.Empty||r.Note.Trim().Length<5)return BadRequest();
        var hint=await Visible().AsNoTracking().SingleOrDefaultAsync(b=>b.Id==id,ct);if(hint is null)return NotFound();
        var venue=await db.Courts.Where(c=>c.Id==hint.CourtId).Select(c=>c.VenueId).SingleAsync(ct);
        await using var tx=await db.Database.BeginTransactionAsync(ct);
        if(User.IsInRole("employee"))await StaffAccess.LockAsync(db,Actor,ct);
        await VenueWrites.LockAsync(db,venue,ct);
        var b=await Visible().SingleOrDefaultAsync(b=>b.Id==id,ct);if(b is null)return Forbid();
        var old=await db.Set<BookingPaymentAction>().SingleOrDefaultAsync(a=>a.Id==r.RequestId,ct);
        if(old is not null)return old.BookingId==id&&old.ActorId==Actor&&old.Approve==r.Approve&&old.Note==r.Note.Trim()?Ok(new{saved=true}):Changed();
        var p=await db.Set<BookingTransfer>().SingleOrDefaultAsync(p=>p.BookingId==id,ct);
        if(p is null||p.State!="pending"||p.CurrentProofId is null||!BookingPaymentModels.Open(b)||Rev(b.Revision)!=r.Revision)return Changed();
        p.State=r.Approve?"paid":"rejected";p.ReviewNote=r.Note.Trim();
        if(r.Approve){b.PaidAt=DateTimeOffset.UtcNow;b.PaidBy=Actor;}
        else CommunicationNotices.Add(db,b.CustomerId,"booking.proof-rejected:"+r.RequestId,"booking.proof","booking",id.ToString(),"Cần bổ sung minh chứng","Minh chứng chuyển khoản chưa được chấp nhận. Mở lịch đặt để xem lý do.");
        BookingPaymentModels.Touch(db,b);
        db.Add(new BookingPaymentAction{Id=r.RequestId,BookingId=id,ActorId=Actor,Approve=r.Approve,Note=r.Note.Trim(),CreatedAt=DateTimeOffset.UtcNow});
        await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);return Ok(new{saved=true});
    }
}
