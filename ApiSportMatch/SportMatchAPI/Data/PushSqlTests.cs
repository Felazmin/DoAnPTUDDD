using System.Security.Claims;
using System.Text.Json;
using Microsoft.AspNetCore.Http;
using Microsoft.AspNetCore.Mvc;
using Microsoft.EntityFrameworkCore;
using SportMatchAPI.Controllers;
namespace SportMatchAPI.Data;

// Uses isolated SQL fixtures and a fake provider. No request is sent to Firebase.
public static class PushSqlTests {
    sealed class Sender:IPushSender {
        public bool Ready{get;set;}=true; public string ProjectId=>"sportmatch-local-tests";
        public int Calls; public PushResult Result=new("sent"); public Func<Task>? During;
        public async Task<PushResult> Send(PushEnvelope e,CancellationToken ct){Calls++;if(During!=null)await During();return Result;}
    }
    public static async Task Run(SportMatchDbContext db,PushSecrets secrets){
        int checks=0;void Need(bool ok,string label){if(!ok)throw new InvalidOperationException("FAIL "+label);Console.WriteLine("PASS "+label);checks++;}
        var a=Guid.NewGuid();var b=Guid.NewGuid();var deviceId=Guid.NewGuid();var secret=new string('a',64);var otherSecret=new string('b',64);var sender=new Sender();
        var ids=new[]{a,b};var actions=new List<Guid>();
        ApiUser User(Guid id)=>new(){Id=id,Identifier="step10."+id+"@example.invalid",DisplayName="Kiểm thử thông báo",Role="customer",PasswordHash="fixture-not-a-login",Active=true};
        PushController Controller(Guid actor){db.ChangeTracker.Clear();return new(db,secrets,sender){ControllerContext=new(){HttpContext=new DefaultHttpContext{User=new ClaimsPrincipal(new ClaimsIdentity(new[]{new Claim(ClaimTypes.NameIdentifier,actor.ToString()),new Claim(ClaimTypes.Role,"customer"),new Claim("auth_version","0")},"test"))}}};}
        static int Code(IActionResult r)=>r switch {ObjectResult o=>o.StatusCode??200,StatusCodeResult s=>s.StatusCode,ContentResult c=>c.StatusCode??200,_=>0};
        static JsonElement Data(IActionResult r)=>JsonSerializer.SerializeToElement(r is ContentResult c?JsonSerializer.Deserialize<JsonElement>(c.Content!):((ObjectResult)r).Value,new JsonSerializerOptions(JsonSerializerDefaults.Web));
        Guid Action(){var id=Guid.NewGuid();actions.Add(id);return id;}
        async Task<string> Revision(Guid actor)=>Data(await Controller(actor).Status()).GetProperty("revision").GetString()!;
        async Task<IActionResult> Preference(Guid actor,bool enabled)=>await Controller(actor).Preferences(new(Action(),enabled,await Revision(actor)),default);
        async Task<IActionResult> Register(Guid actor,string token="fake-fid-not-a-real-device",string? proof=null,Guid? request=null,Guid? installation=null)=>await Controller(actor).Register(new(request??Action(),installation??deviceId,proof??secret,token,sender.ProjectId),default);
        async Task<Guid> Notice(Guid actor,Action<UserNotice>? change=null){db.ChangeTracker.Clear();var n=new UserNotice{RecipientId=actor,EventKey="step10:"+Guid.NewGuid(),Kind="push.test",Title="Thông báo riêng tư",Message="Nội dung chỉ được xem sau khi xác thực",CreatedAt=DateTimeOffset.UtcNow};change?.Invoke(n);db.Add(n);await db.SaveChangesAsync();db.ChangeTracker.Clear();return n.Id;}
        async Task<PushDelivery> Job(Guid n)=>await db.Set<PushDelivery>().AsNoTracking().SingleAsync(j=>j.NoticeId==n);
        async Task<bool> Deliver(Guid n)=>await PushWorker.Deliver(db,sender,secrets,(await Job(n)).Id);
        try {
            db.AddRange(User(a),User(b));await db.SaveChangesAsync();db.ChangeTracker.Clear();
            var status=Data(await Controller(a).Status());Need(!status.GetProperty("enabled").GetBoolean(),"default preference is opt-out");
            var noJob=await Notice(a);Need(!await db.Set<PushDelivery>().AnyAsync(j=>j.NoticeId==noJob),"opt-out does not enqueue a push");
            Need(Code(await Register(a))==409,"device cannot register without account consent");
            Need(Code(await Preference(a,true))==200,"explicit account consent persists");
            var prefAction=Action();var prefInput=new PushPreferenceInput(prefAction,true,await Revision(a));var first=await Controller(a).Preferences(prefInput,default);var replay=await Controller(a).Preferences(prefInput,default);
            Need(Code(first)==200&&Data(first).GetRawText()==Data(replay).GetRawText(),"preference retry replays same UUID response");
            Need(Code(await Controller(a).Preferences(prefInput with{Enabled=false},default))==409,"same UUID with changed body rejected");
            Need(Code(await Controller(a).Preferences(new(Action(),false,"outdated"),default))==409,"stale cross-device revision rejected");
            sender.Ready=false;Need(Code(await Register(a))==503,"unconfigured provider cannot fake a registration");sender.Ready=true;
            Need(Code(await Controller(a).Register(new(Action(),deviceId,secret,"bad",sender.ProjectId),default))==400,"invalid device target rejected");
            Need(Code(await Controller(a).Register(new(Action(),deviceId,secret,"fake-fid-not-a-real-device","wrong-project"),default))==409,"Firebase project mismatch rejected");
            var regId=Action();var reg=await Register(a,request:regId);var binding=Data(reg).GetProperty("bindingId").GetGuid();
            Need(Code(reg)==200&&binding!=Guid.Empty,"device registration creates binding");
            Need(Data(await Register(a,request:regId)).GetProperty("bindingId").GetGuid()==binding,"registration replay is idempotent");
            Need(Data(await Register(a)).GetProperty("bindingId").GetGuid()==binding,"unchanged refresh retains binding");
            var stored=await db.Set<PushDevice>().AsNoTracking().SingleAsync(d=>d.Id==deviceId);
            Need(stored.TokenCipher!="fake-fid-not-a-real-device"&&secrets.Open(stored.TokenCipher)=="fake-fid-not-a-real-device"&&stored.SecretHash!=secret,"target encrypted and installation proof hashed in SQL");
            var publicStatus=Data(await Controller(a).Status(deviceId)).GetRawText();Need(!publicStatus.Contains("fake-fid")&&!publicStatus.Contains(secret)&&!publicStatus.Contains("TokenCipher"),"status exposes neither target nor proof");
            Need(!Data(await Controller(b).Status(deviceId)).GetProperty("deviceRegistered").GetBoolean(),"other account cannot read device binding");
            Need(Code(await Preference(b,true))==200,"second account can independently opt in");
            Need(Code(await Register(b,proof:otherSecret))==404,"guessing installation without proof cannot steal it");
            Need(Code(await Register(b,installation:Guid.NewGuid()))==409,"same Firebase target cannot bind two installations");
            Guid rolled=Guid.NewGuid();db.ChangeTracker.Clear();await using(var tx=await db.Database.BeginTransactionAsync()){
                db.Add(new UserNotice{Id=rolled,RecipientId=a,EventKey="step10:"+rolled,CreatedAt=DateTimeOffset.UtcNow});await db.SaveChangesAsync();
                Need(await db.Set<PushDelivery>().AnyAsync(j=>j.NoticeId==rolled),"notice and push outbox captured in same transaction");await tx.RollbackAsync();
            }db.ChangeTracker.Clear();Need(!await db.Set<UserNotice>().AnyAsync(n=>n.Id==rolled)&&!await db.Set<PushDelivery>().AnyAsync(j=>j.NoticeId==rolled),"rollback removes notice and push job atomically");
            var n=await Notice(a);Need(await db.Set<PushDelivery>().CountAsync(j=>j.NoticeId==n)==1,"one notice enqueues one delivery per binding");
            Need(Code(await Controller(b).Notice(n,default))==404&&Code(await Controller(a).Notice(n,default))==200,"private notice requires recipient identity");
            Need(await Deliver(n)&&sender.Calls==1&&(await Job(n)).State=="sent","worker records provider acceptance");
            Need(!await Deliver(n)&&sender.Calls==1,"sent delivery never sends twice on repeated worker pass");
            var read=await Notice(a);await db.Set<UserNotice>().Where(x=>x.Id==read).ExecuteUpdateAsync(s=>s.SetProperty(x=>x.ReadAt,DateTimeOffset.UtcNow));
            Need(!await Deliver(read)&&(await Job(read)).State=="cancelled","already-read notice suppressed before send");
            var deleted=await Notice(a);await db.Set<UserNotice>().Where(x=>x.Id==deleted).ExecuteUpdateAsync(s=>s.SetProperty(x=>x.DeletedAt,DateTimeOffset.UtcNow));
            Need(!await Deliver(deleted)&&(await Job(deleted)).State=="cancelled","deleted notice suppressed before send");
            var stale=await Notice(a);var rebound=Data(await Register(b,"fake-fid-rebound-to-account-b")).GetProperty("bindingId").GetGuid();
            Need(rebound!=binding&&!await Deliver(stale)&&(await Job(stale)).State=="cancelled","account switch invalidates queued previous-user delivery");
            Need(Code(await Controller(a).Release(deviceId,new(secret,binding),default))==200&&(await db.Set<PushDevice>().AsNoTracking().SingleAsync(d=>d.Id==deviceId)).Active,"late old logout cannot deactivate new binding");
            Need(Code(await Controller(a).Release(deviceId,new(otherSecret,rebound),default))==404,"anonymous release requires valid installation proof");
            var release=await Notice(b);Need(Code(await Controller(b).Release(deviceId,new(secret,rebound),default))==200&&(await Job(release)).State=="cancelled","logout release cancels own queued binding jobs");
            await Register(a,"fake-fid-active-again-a");var optout=await Notice(a);await Preference(a,false);
            Need((await Job(optout)).State=="cancelled"&&!(await db.Set<PushDevice>().AsNoTracking().SingleAsync(d=>d.Id==deviceId)).Active,"account opt-out disables device and cancels queue");
            await Preference(a,true);await Register(a,"fake-fid-active-again-a");
            var expired=await Notice(a);await db.Set<PushDelivery>().Where(j=>j.NoticeId==expired).ExecuteUpdateAsync(s=>s.SetProperty(j=>j.ExpiresAt,DateTimeOffset.UtcNow.AddSeconds(-1)));
            var before=sender.Calls;Need(!await Deliver(expired)&&sender.Calls==before,"expired TTL never reaches provider");
            var security=await Notice(a);await db.Users.Where(u=>u.Id==a).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.SecurityVersion,1));
            Need(!await Deliver(security)&&(await Job(security)).State=="cancelled","password/security version change invalidates old device");await db.Users.Where(u=>u.Id==a).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.SecurityVersion,0));
            var locked=await Notice(a);await db.Users.Where(u=>u.Id==a).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.Active,false));Need(!await Deliver(locked),"locked account cannot receive pending push");await db.Users.Where(u=>u.Id==a).ExecuteUpdateAsync(s=>s.SetProperty(u=>u.Active,true));
            db.ChangeTracker.Clear(); db.Add(new CommunicationPreference{UserId=a,ReminderEnabled=true,ReminderMinutes=60}); await db.SaveChangesAsync(); var reminder=await Notice(a,x=>{x.Kind="reminder.shift";x.ReferenceKind="shift";x.ReferenceId=Guid.NewGuid().ToString();});Need(!await Deliver(reminder),"removed reminder source is suppressed");
            var retry=await Notice(a);sender.Result=new("retry","provider_busy",30);Need(!await Deliver(retry)&&(await Job(retry)).State=="queued"&&(await Job(retry)).NextAttempt>DateTimeOffset.UtcNow.AddSeconds(20),"transient provider failure retains durable delayed retry");
            await db.Set<PushDelivery>().Where(j=>j.NoticeId==retry).ExecuteUpdateAsync(s=>s.SetProperty(j=>j.NextAttempt,DateTimeOffset.UtcNow.AddSeconds(-1)).SetProperty(j=>j.Attempts,4));Need(!await Deliver(retry)&&(await Job(retry)).State=="failed","provider retries stop after bounded attempts");
            var invalid=await Notice(a);sender.Result=new("invalid","unregistered");await Deliver(invalid);Need(!(await db.Set<PushDevice>().AsNoTracking().SingleAsync(d=>d.Id==deviceId)).Active,"unregistered Firebase target disabled");
            await Register(a,"fake-fid-before-delayed-invalid");var race=await Notice(a);sender.During=async()=>{await Register(a,"fake-fid-newer-than-failed-send");};await Deliver(race);sender.During=null;
            Need((await db.Set<PushDevice>().AsNoTracking().SingleAsync(d=>d.Id==deviceId)).Active,"late invalid response does not disable a refreshed target");
            var payload=JsonSerializer.SerializeToElement(FcmSender.Payload(new("fake-target",Guid.NewGuid(),Guid.NewGuid(),900)));var message=payload.GetProperty("message");
            Need(message.TryGetProperty("fid",out _)&&!message.TryGetProperty("token",out _)&&message.GetProperty("android").GetProperty("ttl").GetString()=="600s","FCM v1 targets registered FID with bounded TTL");
            Need(message.GetProperty("data").EnumerateObject().Count()==3&&!payload.GetRawText().Contains("Thông báo riêng tư"),"tray payload contains only generic text and opaque routing IDs");
            sender.Ready=false;Need(Code(await Controller(a).Test(new(Action()),default))==503,"test button cannot report delivery without provider configuration");
            Console.WriteLine($"Completed {checks} push SQL/provider-isolation checks. Firebase delivery not exercised.");
        } finally {
            db.ChangeTracker.Clear();await db.Set<PushDelivery>().Where(j=>ids.Contains(j.UserId)).ExecuteDeleteAsync();await db.Set<PushDevice>().Where(d=>ids.Contains(d.UserId)).ExecuteDeleteAsync();
            await db.Set<PushAction>().Where(x=>ids.Contains(x.ActorId)).ExecuteDeleteAsync();await db.Set<PushPreference>().Where(p=>ids.Contains(p.UserId)).ExecuteDeleteAsync(); await db.Set<CommunicationPreference>().Where(p=>ids.Contains(p.UserId)).ExecuteDeleteAsync();
            await db.Set<LiveChange>().Where(x=>x.UserId.HasValue&&ids.Contains(x.UserId.Value)).ExecuteDeleteAsync();await db.Set<UserNotice>().Where(n=>ids.Contains(n.RecipientId)).ExecuteDeleteAsync();await db.Users.Where(u=>ids.Contains(u.Id)).ExecuteDeleteAsync();
        }
    }
}
