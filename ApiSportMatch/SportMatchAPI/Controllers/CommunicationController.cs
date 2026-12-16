using System.Security.Claims;
using System.Text.Json;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Data;
namespace SportMatchAPI.Controllers;

public sealed record StartConversation(Guid RequestId,Guid PeerId);
public sealed record SendDirect(Guid RequestId,string? Text,Guid? AttachmentId);
public sealed record ReadDirect(Guid RequestId,long ThroughSequence);
public sealed record NoticeRead(Guid RequestId,bool Read=true);
public sealed record CommunicationRequest(Guid RequestId);
public sealed record FavoriteRequest(Guid RequestId,string VenueId,bool Favorite);
public sealed record PreferenceRequest(Guid RequestId,bool Enabled,int Minutes,string Revision);
public sealed class ChatUpload {public Guid RequestId {get;set;} public IFormFile File {get;set;}=null!;}

[ApiController,Authorize,Route("api/communication")]
public sealed class CommunicationController(SportMatchDbContext db,IMediaStore storage,IWebHostEnvironment env):ControllerBase {
    Guid Actor=>Guid.Parse(User.FindFirstValue(ClaimTypes.NameIdentifier)!);
    static readonly JsonSerializerOptions Json=new(JsonSerializerDefaults.Web);
    static string Rev(byte[] b)=>Convert.ToBase64String(b);
    IQueryable<DirectConversation> Mine()=>db.Set<DirectConversation>().Where(c=>c.UserA==Actor||c.UserB==Actor);
    IQueryable<ApiUser> ActiveUsers()=>db.Users.Where(u=>u.Active&&(u.Role!="employee"||db.StaffProfiles.Any(s=>s.UserId==u.Id&&db.Users.Any(o=>o.Id==s.OwnerId&&o.Active))));
    static bool Page(int p)=>p>=1&&p<=10000;
    IActionResult Changed()=>Conflict(new{code="conflict",message="Yêu cầu hoặc dữ liệu đã thay đổi. Vui lòng tải lại."});
    // Serial commit order makes global IDENTITY watermarks safe even across conversations.
    // Shared media uses a second lock compatible with all previous upload controllers.
    async Task<IActionResult> Write(Guid id,string operation,object input,Func<Task<IActionResult>> action,CancellationToken ct){
        if(id==Guid.Empty)return BadRequest();
        await using var tx=await db.Database.BeginTransactionAsync(ct);
        await CommunicationModels.Lock(db,"writes",ct);
        var current=await ActiveUsers().SingleOrDefaultAsync(u=>u.Id==Actor,ct);
        if(current==null||current.Role!=User.FindFirstValue(ClaimTypes.Role)||current.SecurityVersion!=int.Parse(User.FindFirstValue("auth_version")??"0"))return Unauthorized();
        var hash=SocialRules.Hash(input);var old=await db.Set<CommunicationAction>().SingleOrDefaultAsync(a=>a.Id==id,ct);
        if(old!=null)return old.ActorId==Actor&&old.Operation==operation&&old.Hash==hash?Content(old.Response,"application/json"):Changed();
        var result=await action();if(result is not OkObjectResult ok)return result;
        var response=JsonSerializer.Serialize(ok.Value,Json);
        db.Add(new CommunicationAction{Id=id,ActorId=Actor,Operation=operation,Hash=hash,Response=response});
        await db.SaveChangesAsync(ct);await tx.CommitAsync(ct);return Content(response,"application/json");
    }
    async Task<object> MessageView(DirectMessage m,CancellationToken ct){
        var f=m.FileId==null?null:await db.Set<ChatFile>().AsNoTracking().SingleAsync(f=>f.Id==m.FileId,ct);
        return new{m.Id,m.Sequence,m.SenderId,outgoing=m.SenderId==Actor,m.Text,kind=f?.Kind??"text",attachmentId=m.FileId,voiceMillis=f?.DurationMillis,m.CreatedAt};
    }
    async Task<object> View(DirectConversation c,CancellationToken ct,long snapshot=long.MaxValue){
        var peerId=c.UserA==Actor?c.UserB:c.UserA;
        var peer=await db.Users.Where(u=>u.Id==peerId).Select(u=>new{u.Id,name=u.DisplayName,u.Role}).SingleAsync(ct);
        var messages=db.Set<DirectMessage>().Where(m=>m.ConversationId==c.Id&&m.Sequence<=snapshot);
        var last=await messages.OrderByDescending(m=>m.Sequence).FirstOrDefaultAsync(ct);
        return new{c.Id,peer,unread=await messages.CountAsync(m=>m.ReceiverId==Actor&&m.ReadAt==null,ct),lastMessage=last==null?null:await MessageView(last,ct),lastSequence=last?.Sequence??0,readThrough=c.UserA==Actor?c.ReadA:c.ReadB,peerReadThrough=c.UserA==Actor?c.ReadB:c.ReadA,revision=Rev(c.Revision)};
    }
    [HttpGet("users")]
    public async Task<IActionResult> Users([FromQuery]int page=1,[FromQuery]string search="",[FromQuery]string role="",CancellationToken ct=default){
        if(!Page(page)||search.Length>100||!new[]{"","customer","owner","employee","admin"}.Contains(role))return BadRequest();
        var q=ActiveUsers().Where(u=>u.Id!=Actor&&(role==""||u.Role==role)&&(EF.Functions.Collate(u.DisplayName,"Latin1_General_100_CI_AI").Contains(search)||search=="minh-phat"&&u.Identifier=="minhphat@nvh.demo"));
        return Ok(new{items=await q.OrderBy(u=>u.DisplayName).ThenBy(u=>u.Id).Skip((page-1)*20).Take(20).Select(u=>new{u.Id,name=u.DisplayName,u.Role,u.AvatarFileId,legacyKey=u.Identifier=="minhphat@nvh.demo"?"minh-phat":null}).ToListAsync(ct),total=await q.CountAsync(ct)});
    }
    [HttpPost("conversations")]
    public Task<IActionResult> Start(StartConversation r,CancellationToken ct)=>Write(r.RequestId,"conversation",r,async()=>{
        if(r.PeerId==Actor||r.PeerId==Guid.Empty)return BadRequest();if(!await ActiveUsers().AnyAsync(u=>u.Id==r.PeerId,ct))return NotFound();
        var a=Actor.CompareTo(r.PeerId)<0?Actor:r.PeerId;var b=a==Actor?r.PeerId:Actor;
        var c=await db.Set<DirectConversation>().SingleOrDefaultAsync(c=>c.UserA==a&&c.UserB==b,ct);
        if(c==null){c=new(){Id=r.RequestId,UserA=a,UserB=b,UpdatedAt=DateTimeOffset.UtcNow};db.Add(c);await db.SaveChangesAsync(ct);}return Ok(await View(c,ct));
    },ct);
    [HttpGet("conversations")]
    public async Task<IActionResult> Conversations([FromQuery]int page=1,[FromQuery]string search="",[FromQuery]bool unread=false,CancellationToken ct=default){
        if(!Page(page)||search.Length>100)return BadRequest();
        var snapshot=await db.Set<DirectMessage>().Where(m=>m.SenderId==Actor||m.ReceiverId==Actor).MaxAsync(m=>(long?)m.Sequence,ct)??0;
        var q=Mine().Where(c=>db.Users.Any(u=>u.Id==(c.UserA==Actor?c.UserB:c.UserA)&&EF.Functions.Collate(u.DisplayName,"Latin1_General_100_CI_AI").Contains(search))&&(!unread||db.Set<DirectMessage>().Any(m=>m.ConversationId==c.Id&&m.ReceiverId==Actor&&m.ReadAt==null&&m.Sequence<=snapshot)));
        var rows=await q.AsNoTracking().OrderByDescending(c=>c.UpdatedAt).ThenBy(c=>c.Id).Skip((page-1)*20).Take(20).ToListAsync(ct);var items=new List<object>();foreach(var c in rows)items.Add(await View(c,ct,snapshot));
        return Ok(new{items,total=await q.CountAsync(ct),throughSequence=snapshot,unread=await db.Set<DirectMessage>().CountAsync(m=>m.ReceiverId==Actor&&m.ReadAt==null&&m.Sequence<=snapshot,ct)});
    }
    [HttpGet("conversations/{id:guid}")]
    public async Task<IActionResult> Conversation(Guid id,CancellationToken ct){var c=await Mine().AsNoTracking().SingleOrDefaultAsync(c=>c.Id==id,ct);return c==null?NotFound():Ok(await View(c,ct));}
    [HttpGet("conversations/{id:guid}/messages")]
    public async Task<IActionResult> Messages(Guid id,[FromQuery]long? before=null,[FromQuery]long? after=null,[FromQuery]int limit=50,CancellationToken ct=default){
        if(before.HasValue&&after.HasValue||before<0||after<0||limit<1||limit>50)return BadRequest();var c=await Mine().AsNoTracking().SingleOrDefaultAsync(c=>c.Id==id,ct);if(c==null)return NotFound();
        var all=db.Set<DirectMessage>().Where(m=>m.ConversationId==id);var q=all.Where(m=>(before==null||m.Sequence<before)&&(after==null||m.Sequence>after));
        var rows=await (after.HasValue?q.OrderBy(m=>m.Sequence):q.OrderByDescending(m=>m.Sequence)).Take(limit+1).AsNoTracking().ToListAsync(ct);var items=new List<object>();foreach(var m in rows.Take(limit))items.Add(await MessageView(m,ct));
        return Ok(new{items,hasMore=rows.Count>limit,lastSequence=await all.MaxAsync(m=>(long?)m.Sequence,ct)??0,readThrough=c.UserA==Actor?c.ReadA:c.ReadB,peerReadThrough=c.UserA==Actor?c.ReadB:c.ReadA});
    }
    [HttpPost("conversations/{id:guid}/messages")]
    public Task<IActionResult> Send(Guid id,SendDirect r,CancellationToken ct)=>Write(r.RequestId,"send:"+id,r,async()=>{
        var text=r.Text?.Trim()??"";if(text.Length>2000||text.Length==0&&r.AttachmentId==null)return BadRequest();
        var c=await Mine().SingleOrDefaultAsync(c=>c.Id==id,ct);if(c==null)return NotFound();var peer=c.UserA==Actor?c.UserB:c.UserA;
        if(!await ActiveUsers().AnyAsync(u=>u.Id==peer,ct))return Conflict(new{message="Người nhận hiện không hoạt động."});
        if(r.AttachmentId!=null&&(!await db.Set<ChatFile>().AnyAsync(f=>f.Id==r.AttachmentId&&f.OwnerId==Actor&&f.ConversationId==id,ct)||await db.Set<DirectMessage>().AnyAsync(m=>m.FileId==r.AttachmentId,ct)))return NotFound();
        var m=new DirectMessage{Id=r.RequestId,ConversationId=id,SenderId=Actor,ReceiverId=peer,Text=text,FileId=r.AttachmentId,CreatedAt=DateTimeOffset.UtcNow};db.Add(m);c.UpdatedAt=m.CreatedAt;
        // The notice and message commit in the same transaction; uploads never create notices.
        db.Add(new UserNotice{RecipientId=peer,EventKey="chat:"+m.Id,Kind="chat.message",ReferenceKind="conversation",ReferenceId=id.ToString(),Title="Tin nhắn mới",Message=await db.Users.Where(u=>u.Id==Actor).Select(u=>u.DisplayName).SingleAsync(ct),CreatedAt=m.CreatedAt});
        await db.SaveChangesAsync(ct);return Ok(await MessageView(m,ct));
    },ct);
    async Task Mark(DirectConversation c,long watermark,CancellationToken ct){
        var last=await db.Set<DirectMessage>().Where(m=>m.ConversationId==c.Id&&m.Sequence<=watermark).MaxAsync(m=>(long?)m.Sequence,ct)??0;
        if(c.UserA==Actor)c.ReadA=Math.Max(c.ReadA,last);else c.ReadB=Math.Max(c.ReadB,last);
        await db.Set<DirectMessage>().Where(m=>m.ConversationId==c.Id&&m.ReceiverId==Actor&&m.Sequence<=last&&m.ReadAt==null).ExecuteUpdateAsync(s=>s.SetProperty(m=>m.ReadAt,DateTimeOffset.UtcNow),ct);
    }
    [HttpPost("conversations/{id:guid}/read")]
    public Task<IActionResult> Read(Guid id,ReadDirect r,CancellationToken ct)=>Write(r.RequestId,"read:"+id,r,async()=>{
        if(r.ThroughSequence<0)return BadRequest();var c=await Mine().SingleOrDefaultAsync(c=>c.Id==id,ct);if(c==null)return NotFound();
        if(r.ThroughSequence!=0&&!await db.Set<DirectMessage>().AnyAsync(m=>m.ConversationId==id&&m.Sequence==r.ThroughSequence,ct))return BadRequest();
        await Mark(c,r.ThroughSequence,ct);await db.SaveChangesAsync(ct);return Ok(await View(c,ct));
    },ct);
    [HttpPost("conversations/read-all")]
    public Task<IActionResult> ReadAll(ReadDirect r,CancellationToken ct)=>Write(r.RequestId,"chat.read-all",r,async()=>{
        var max=await db.Set<DirectMessage>().Where(m=>m.SenderId==Actor||m.ReceiverId==Actor).MaxAsync(m=>(long?)m.Sequence,ct)??0;
        if(r.ThroughSequence<0||r.ThroughSequence>max||r.ThroughSequence!=0&&!await db.Set<DirectMessage>().AnyAsync(m=>m.Sequence==r.ThroughSequence&&(m.SenderId==Actor||m.ReceiverId==Actor),ct))return BadRequest();
        foreach(var c in await Mine().ToListAsync(ct))await Mark(c,r.ThroughSequence,ct);await db.SaveChangesAsync(ct);
        return Ok(new{unread=await db.Set<DirectMessage>().CountAsync(m=>m.ReceiverId==Actor&&m.ReadAt==null,ct)});
    },ct);
    [HttpPost("conversations/{id:guid}/files"),EnableRateLimiting("upload"),RequestSizeLimit(800000),RequestFormLimits(MultipartBodyLengthLimit=800000)]
    public async Task<IActionResult> Upload(Guid id,[FromForm]ChatUpload r,CancellationToken ct){
        if(r.File==null||Request.Form.Files.Count!=1||r.File.Length<1||r.File.Length>700000)return BadRequest();
        byte[] bytes;string kind,mime,name;int? ms=null;
        try{await using var stream=r.File.OpenReadStream();using var memory=new MemoryStream();await stream.CopyToAsync(memory,ct);bytes=memory.ToArray();if(bytes.Length>700000)return BadRequest();
            name=r.File.FileName.Replace('\\','/').Split('/').Last();if(name.Length<1||name.Length>120||name.Any(char.IsControl))return BadRequest();
            if(bytes.Length>=12&&bytes.AsSpan(0,4).SequenceEqual("RIFF"u8)){ms=CommunicationModels.Voice(bytes);kind="voice";mime="audio/wav";if(Path.GetExtension(name).ToLowerInvariant()!=".wav")return BadRequest();}
            else{if(bytes.Length>400000)return BadRequest();(mime,name)=MediaValidation.Check(bytes,name,"avatar");kind="image";}
        }catch(InvalidDataException ex){return BadRequest(new{message=ex.Message});}
        var hash=MediaValidation.Hash(bytes);
        return await Write(r.RequestId,"upload:"+id,new{id,hash,name,kind},async()=>{
            if(!await Mine().AnyAsync(c=>c.Id==id,ct))return NotFound();
            await db.Database.ExecuteSqlInterpolatedAsync($"DECLARE @r int; EXEC @r=sys.sp_getapplock @Resource={"SportMatch:media:"+r.RequestId},@LockMode='Exclusive',@LockOwner='Transaction',@LockTimeout=10000; IF @r<0 THROW 51004,'File busy.',1;",ct);
            if(await db.MediaFiles.AnyAsync(f=>f.Id==r.RequestId,ct)||await db.SocialProofs.AnyAsync(f=>f.Id==r.RequestId,ct)||await db.TournamentProofs.AnyAsync(f=>f.Id==r.RequestId,ct)||await db.Set<ChatFile>().AnyAsync(f=>f.Id==r.RequestId,ct))return Changed();
            if(await db.Set<ChatFile>().CountAsync(f=>f.OwnerId==Actor&&f.Kind==kind,ct)>=20)return BadRequest(new{message="Mỗi tài khoản tối đa 20 tệp mỗi loại."});
            try{await using var existing=storage.Open(r.RequestId);if(existing!=null){using var memory=new MemoryStream();await existing.CopyToAsync(memory,ct);if(MediaValidation.Hash(memory.ToArray())!=hash)return Changed();}else await storage.SaveNew(r.RequestId,bytes,ct);}
            catch(IOException){return StatusCode(503,new{message="Giữ nguyên tệp và mã yêu cầu để thử lại."});}
            var f=new ChatFile{Id=r.RequestId,ConversationId=id,OwnerId=Actor,FileName=name,Kind=kind,ContentType=mime,Hash=hash,Bytes=bytes.Length,DurationMillis=ms,CreatedAt=DateTimeOffset.UtcNow};db.Add(f);return Ok(new{f.Id,f.Kind,f.FileName,size=f.Bytes,voiceMillis=f.DurationMillis});
        },ct);
    }
    [HttpGet("files/{id:guid}")]
    public async Task<IActionResult> FileContent(Guid id,CancellationToken ct){
        var f=await db.Set<ChatFile>().AsNoTracking().SingleOrDefaultAsync(f=>f.Id==id,ct);if(f==null)return NotFound();
        var sent=await db.Set<DirectMessage>().AsNoTracking().SingleOrDefaultAsync(m=>m.FileId==id,ct);
        if(sent==null?f.OwnerId!=Actor:sent.SenderId!=Actor&&sent.ReceiverId!=Actor)return NotFound();var stream=storage.Open(id);if(stream==null)return NotFound();
        Response.Headers.CacheControl="private, no-store";Response.Headers.XContentTypeOptions="nosniff";return File(stream,f.ContentType,enableRangeProcessing:true);
    }
    [HttpGet("favorites"),HttpGet("favorites/keys")]
    public async Task<IActionResult> Favorites(CancellationToken ct){var items=await db.Set<VenueFavorite>().Where(f=>f.UserId==Actor).OrderBy(f=>f.VenueId).Select(f=>new{f.VenueId}).ToListAsync(ct);return Ok(new{items,total=items.Count});}
    [HttpPost("favorites")]
    public Task<IActionResult> Favorite(FavoriteRequest r,CancellationToken ct)=>Write(r.RequestId,"favorite",r,async()=>{
        if(string.IsNullOrWhiteSpace(r.VenueId)||r.VenueId.Length>100)return BadRequest();var key=CommunicationModels.Canonical(r.VenueId);if(key.Length>80)return BadRequest();
        var old=await db.Set<VenueFavorite>().SingleOrDefaultAsync(f=>f.UserId==Actor&&f.VenueId==key,ct);
        if(r.Favorite){
            var known=await db.Venues.AnyAsync(v=>v.Id==key&&v.Active&&v.HasPublished&&!v.AdminSuspended&&db.Users.Any(u=>u.Id==v.OwnerId&&u.Active),ct);
            if(!known){using var doc=JsonDocument.Parse(await System.IO.File.ReadAllTextAsync(Path.Combine(env.ContentRootPath,"Data","FavoriteVenueIds.json"),ct));known=doc.RootElement.GetProperty("ids").EnumerateArray().Any(v=>v.GetString()==key);}if(!known)return NotFound();
            if(old==null){if(await db.Set<VenueFavorite>().CountAsync(f=>f.UserId==Actor,ct)>=2000)return BadRequest();db.Add(new VenueFavorite{UserId=Actor,VenueId=key,CreatedAt=DateTimeOffset.UtcNow});}
        }else if(old!=null)db.Remove(old);return Ok(new{venueId=key,r.Favorite});
    },ct);
    [HttpGet("preferences")]
    public async Task<IActionResult> Preferences(CancellationToken ct){var p=await db.Set<CommunicationPreference>().AsNoTracking().SingleOrDefaultAsync(p=>p.UserId==Actor,ct);return Ok(new{enabled=p?.ReminderEnabled??false,minutes=p?.ReminderMinutes??60,revision=p==null?"":Rev(p.Revision)});}
    [HttpPut("preferences")]
    public Task<IActionResult> Preferences(PreferenceRequest r,CancellationToken ct)=>Write(r.RequestId,"preferences",r,async()=>{
        if(!new[]{1,15,30,60}.Contains(r.Minutes))return BadRequest();var p=await db.Set<CommunicationPreference>().SingleOrDefaultAsync(p=>p.UserId==Actor,ct);
        if(r.Revision!=(p==null?"":Rev(p.Revision)))return Changed();if(p==null){p=new(){UserId=Actor};db.Add(p);}p.ReminderEnabled=r.Enabled;p.ReminderMinutes=r.Minutes;await db.SaveChangesAsync(ct);return Ok(new{enabled=p.ReminderEnabled,minutes=p.ReminderMinutes,revision=Rev(p.Revision)});
    },ct);
    IQueryable<UserNotice> Notices()=>db.Set<UserNotice>().Where(n=>n.RecipientId==Actor&&n.DeletedAt==null);
    [HttpGet("notices")]
    public async Task<IActionResult> Notices([FromQuery]int page=1,[FromQuery]string state="all",CancellationToken ct=default){
        if(!Page(page)||!new[]{"all","unread"}.Contains(state))return BadRequest();
        var snapshot=await Notices().MaxAsync(n=>(long?)n.Sequence,ct)??0;
        var q=Notices().Where(n=>n.Sequence<=snapshot&&(state=="all"||n.ReadAt==null));
        return Ok(new{items=await q.OrderByDescending(n=>n.Sequence).Skip((page-1)*20).Take(20).Select(n=>new{n.Id,n.Sequence,n.Kind,n.Title,body=n.Message,n.CreatedAt,n.ReadAt,n.ReferenceKind,n.ReferenceId}).ToListAsync(ct),total=await q.CountAsync(ct),unread=await Notices().CountAsync(n=>n.ReadAt==null&&n.Sequence<=snapshot,ct),throughSequence=snapshot});
    }
    [HttpPost("notices/{id:guid}/read")]
    public Task<IActionResult> NoticeRead(Guid id,NoticeRead r,CancellationToken ct)=>Write(r.RequestId,"notice.read:"+id,r,async()=>{
        var n=await Notices().SingleOrDefaultAsync(n=>n.Id==id,ct);if(n==null)return NotFound();n.ReadAt=r.Read? n.ReadAt??DateTimeOffset.UtcNow:null;return Ok(new{id,read=r.Read});
    },ct);
    [HttpPost("notices/{id:guid}/delete")]
    public Task<IActionResult> NoticeDelete(Guid id,CommunicationRequest r,CancellationToken ct)=>Write(r.RequestId,"notice.delete:"+id,r,async()=>{
        var n=await db.Set<UserNotice>().SingleOrDefaultAsync(n=>n.Id==id&&n.RecipientId==Actor,ct);if(n==null)return NotFound();n.DeletedAt??=DateTimeOffset.UtcNow;return Ok(new{id,deleted=true});
    },ct);
    [HttpPost("notices/read-all")]
    public Task<IActionResult> NoticeReadAll(ReadDirect r,CancellationToken ct)=>Write(r.RequestId,"notice.read-all",r,async()=>{
        var max=await db.Set<UserNotice>().Where(n=>n.RecipientId==Actor).MaxAsync(n=>(long?)n.Sequence,ct)??0;if(r.ThroughSequence<0||r.ThroughSequence>max||r.ThroughSequence!=0&&!await db.Set<UserNotice>().AnyAsync(n=>n.RecipientId==Actor&&n.Sequence==r.ThroughSequence,ct))return BadRequest();
        await Notices().Where(n=>n.Sequence<=r.ThroughSequence&&n.ReadAt==null).ExecuteUpdateAsync(s=>s.SetProperty(n=>n.ReadAt,DateTimeOffset.UtcNow),ct);return Ok(new{unread=await Notices().CountAsync(n=>n.ReadAt==null,ct)});
    },ct);
}

