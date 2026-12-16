using System.Security.Claims;
using System.Text.Json;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed record PushPreferenceInput(Guid RequestId,bool Enabled,string Revision);
public sealed record PushRegisterInput(Guid RequestId,Guid InstallationId,string Secret,string Token,string ProjectId);
public sealed record PushReleaseInput(string Secret,Guid BindingId);
public sealed record PushTestInput(Guid RequestId);
[ApiController,Authorize,Route("api/push"),RequestSizeLimit(12000)]
public sealed class PushController(SportMatchDbContext db,PushSecrets secrets,IPushSender sender):ControllerBase {
    Guid Actor=>Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    static readonly JsonSerializerOptions Json=new(JsonSerializerDefaults.Web);
    static string Revision(PushPreference? p)=>p==null?"":Convert.ToBase64String(p.Revision);
    async Task<IActionResult> Write(Guid id,string operation,object body,Func<ApiUser,Task<IActionResult>> action,CancellationToken ct){
        if(id==Guid.Empty)return BadRequest();
        await using var tx=await db.Database.BeginTransactionAsync(ct);
        await CommunicationModels.Lock(db,"notice-append",ct);await CommunicationModels.Lock(db,"push-registry",ct);
        var version=int.TryParse(User.FindFirstValue("auth_version"),out var sv)?sv:0;
        var user=await db.Users.SingleOrDefaultAsync(u=>u.Id==Actor&&u.Active&&u.SecurityVersion==version&&u.Role==User.FindFirstValue(ClaimTypes.Role),ct);
        if(user==null||user.Role=="employee"&&!await db.StaffProfiles.AnyAsync(p=>p.UserId==Actor&&db.Users.Any(o=>o.Id==p.OwnerId&&o.Active),ct))return Unauthorized();
        var hash=SocialRules.Hash(body);var old=await db.Set<PushAction>().SingleOrDefaultAsync(a=>a.Id==id,ct);
        if(old!=null)return old.ActorId==Actor&&old.Operation==operation&&old.Hash==hash?Content(old.Response,"application/json"):Conflict(new{message="Mã yêu cầu đã được dùng với dữ liệu khác."});
        var result=await action(user);if(result is not OkObjectResult ok)return result;
        var response=JsonSerializer.Serialize(ok.Value,Json);
        db.Add(new PushAction{Id=id,ActorId=Actor,Operation=operation,Hash=hash,Response=response});
        await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);return Content(response,"application/json");
    }
    [HttpGet("status")]
    public async Task<IActionResult> Status([FromQuery]Guid? installationId=null,CancellationToken ct=default){
        var pref=await db.Set<PushPreference>().AsNoTracking().SingleOrDefaultAsync(p=>p.UserId==Actor,ct);
        var device=installationId==null?null:await db.Set<PushDevice>().AsNoTracking().SingleOrDefaultAsync(d=>d.Id==installationId&&d.UserId==Actor&&d.Active,ct);
        return Ok(new{ready=sender.Ready,projectId=sender.ProjectId,enabled=pref?.Enabled??false,revision=Revision(pref),deviceRegistered=device!=null,bindingId=device?.BindingId});
    }
    [HttpPut("preferences"),EnableRateLimiting("account")]
    public Task<IActionResult> Preferences(PushPreferenceInput r,CancellationToken ct)=>Write(r.RequestId,"preferences",r,async _=>{
        var p=await db.Set<PushPreference>().SingleOrDefaultAsync(p=>p.UserId==Actor,ct);
        if(r.Revision!=Revision(p))return Conflict(new{message="Cài đặt đã đổi trên thiết bị khác. Vui lòng tải lại."});
        if(p==null){p=new(){UserId=Actor};db.Add(p);}p.Enabled=r.Enabled;
        if(!r.Enabled){
            await db.Set<PushDevice>().Where(d=>d.UserId==Actor&&d.Active).ExecuteUpdateAsync(s=>s.SetProperty(d=>d.Active,false).SetProperty(d=>d.TokenHash,(string?)null).SetProperty(d=>d.TokenCipher,""),ct);
            await db.Set<PushDelivery>().Where(j=>j.UserId==Actor&&j.State=="queued").ExecuteUpdateAsync(s=>s.SetProperty(j=>j.State,"cancelled").SetProperty(j=>j.ErrorCode,"opted_out"),ct);
        }
        await db.SaveChangesAsync(ct);return Ok(new{enabled=p.Enabled,revision=Revision(p)});
    },ct);
    [HttpPost("devices"),EnableRateLimiting("account")]
    public Task<IActionResult> Register(PushRegisterInput r,CancellationToken ct)=>Write(r.RequestId,"register",r,async user=>{
        var secretHash=PushSecrets.SecretHash(r.Secret);
        if(r.InstallationId==Guid.Empty||secretHash==null||r.Token is not {Length:>=20 and <=4096}||r.Token.Any(c=>char.IsWhiteSpace(c)||char.IsControl(c)))return BadRequest(new{message="Thông tin đăng ký thiết bị không hợp lệ."});
        if(!sender.Ready)return StatusCode(503,new{message="Máy chủ chưa cấu hình thông báo đẩy."});
        if(r.ProjectId!=sender.ProjectId)return Conflict(new{message="Ứng dụng và máy chủ chưa dùng cùng dự án Firebase."});
        if(!await db.Set<PushPreference>().AnyAsync(p=>p.UserId==Actor&&p.Enabled,ct))return Conflict(new{message="Chưa bật thông báo đẩy cho tài khoản."});
        var device=await db.Set<PushDevice>().SingleOrDefaultAsync(d=>d.Id==r.InstallationId,ct);
        if(device!=null&&!PushSecrets.Matches(device.SecretHash,r.Secret))return NotFound();
        var hash=PushSecrets.TokenHash(r.Token);
        if(await db.Set<PushDevice>().AnyAsync(d=>d.Id!=r.InstallationId&&d.TokenHash==hash,ct))return Conflict(new{message="Thiết bị đã có một đăng ký khác. Vui lòng thử đăng ký lại."});
        if(device==null){
            if(await db.Set<PushDevice>().CountAsync(d=>d.UserId==Actor,ct)>=100)return BadRequest(new{message="Tài khoản đã đạt giới hạn số thiết bị đã đăng ký."});
            device=new(){Id=r.InstallationId,UserId=Actor,SecretHash=secretHash};db.Add(device);
        }
        if(!device.Active||device.UserId!=Actor||device.SecurityVersion!=user.SecurityVersion||device.TokenHash!=hash)device.BindingId=Guid.NewGuid();
        device.SessionId=Guid.TryParse(User.FindFirstValue("session_id"),out var sessionId)?sessionId:null;device.UserId=Actor;device.SecurityVersion=user.SecurityVersion;device.TokenHash=hash;device.TokenCipher=secrets.Protect(r.Token);device.Active=true;device.UpdatedAt=DateTimeOffset.UtcNow;
        return Ok(new{installationId=device.Id,bindingId=device.BindingId,registered=true});
    },ct);
    // A high-entropy installation proof permits logout cleanup after the API bearer is cleared.
    // Comparing binding IDs makes a late old-user logout harmless after the device changes accounts.
    [HttpPost("devices/{id:guid}/release"),AllowAnonymous,EnableRateLimiting("account")]
    public async Task<IActionResult> Release(Guid id,PushReleaseInput r,CancellationToken ct){
        if(PushSecrets.SecretHash(r.Secret)==null||r.BindingId==Guid.Empty)return BadRequest();
        await using var tx=await db.Database.BeginTransactionAsync(ct);await CommunicationModels.Lock(db,"notice-append",ct);await CommunicationModels.Lock(db,"push-registry",ct);
        var device=await db.Set<PushDevice>().SingleOrDefaultAsync(d=>d.Id==id,ct);
        if(device==null||!PushSecrets.Matches(device.SecretHash,r.Secret))return NotFound();
        if(device.BindingId==r.BindingId){
            device.Active=false;device.TokenHash=null;device.TokenCipher="";
            await db.Set<PushDelivery>().Where(j=>j.DeviceId==id&&j.BindingId==r.BindingId&&j.State=="queued").ExecuteUpdateAsync(s=>s.SetProperty(j=>j.State,"cancelled").SetProperty(j=>j.ErrorCode,"released"),ct);
            await db.SaveChangesAsync(ct);
        }
        await tx.CommitAsync(ct);return Ok(new{released=true});
    }
    [HttpPost("test"),EnableRateLimiting("account")]
    public Task<IActionResult> Test(PushTestInput r,CancellationToken ct)=>Write(r.RequestId,"test",r,async _=>{
        if(!sender.Ready)return StatusCode(503,new{message="Máy chủ chưa cấu hình thông báo đẩy."});
        if(!await db.Set<PushPreference>().AnyAsync(p=>p.UserId==Actor&&p.Enabled,ct)||!await db.Set<PushDevice>().AnyAsync(d=>d.UserId==Actor&&d.Active,ct))return Conflict(new{message="Hãy bật thông báo và đăng ký thiết bị trước."});
        var notice=new UserNotice{Id=r.RequestId,RecipientId=Actor,EventKey="push.test:"+r.RequestId,Kind="push.test",ReferenceKind="none",ReferenceId="",Title="Kiểm tra thông báo đẩy",Message="Thông báo kiểm tra do bạn yêu cầu từ SportMatch.",CreatedAt=DateTimeOffset.UtcNow};db.Add(notice);
        return Ok(new{noticeId=notice.Id,state="queued"});
    },ct);
    [HttpGet("notices/{id:guid}")]
    public async Task<IActionResult> Notice(Guid id,CancellationToken ct){
        var n=await db.Set<UserNotice>().AsNoTracking().SingleOrDefaultAsync(n=>n.Id==id&&n.RecipientId==Actor&&n.DeletedAt==null,ct);
        return n==null?NotFound():Ok(new{n.Id,n.Title,body=n.Message,n.CreatedAt,n.ReadAt,n.ReferenceKind,n.ReferenceId});
    }
}
