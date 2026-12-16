using Microsoft.EntityFrameworkCore;
using Microsoft.AspNetCore.Authentication.BearerToken;
using Microsoft.Extensions.Options;
using System.Security.Claims;
namespace SportMatchAPI.Data;
public static class SessionSqlTests {
 sealed class Clock:TimeProvider {public DateTimeOffset Now=DateTimeOffset.UtcNow;public override DateTimeOffset GetUtcNow()=>Now;}
 sealed class Firebase:IFirebaseIdentityVerifier,IFirebaseSessionState {
  public bool Ready=>true;public string ProjectId=>"session-tests";public bool Active=true;public int Revokes;public FirebaseLoginFailure? Failure;
  public required VerifiedFirebaseIdentity Identity;
  public Task<VerifiedFirebaseIdentity> Verify(string token,CancellationToken ct){if(Failure!=null)throw Failure;return Task.FromResult(Identity);}
  public Task<bool> Valid(string uid,long time,CancellationToken ct)=>Task.FromResult(Active);
  public Task Revoke(string uid,CancellationToken ct){Revokes++;return Task.CompletedTask;}
 }
 public static async Task Run(SportMatchDbContext db,IOptionsMonitor<BearerTokenOptions> options){
  var ids=new List<Guid>();var clock=new Clock();var marker="session-test-"+Guid.NewGuid().ToString("N");int checks=0;
  void Need(bool ok,string label){if(!ok)throw new InvalidOperationException("FAIL "+label);checks++;Console.WriteLine("PASS "+label);}
  var firebase=new Firebase{Identity=new("session-tests",marker,marker+"@example.invalid",true,"password","Khách thử",clock.Now.ToUnixTimeSeconds())};
  ApiSessions Service()=>new(db,firebase,firebase,options,clock);
  async Task<ApiUser> User(string role="customer") {var u=new ApiUser{Id=Guid.NewGuid(),Identifier=marker+ids.Count+"@example.invalid",DisplayName="Kiểm thử phiên",Role=role,PasswordHash="not-used"};ids.Add(u.Id);db.Add(u);await db.SaveChangesAsync();db.ChangeTracker.Clear();return u;}
  async Task Error(Func<Task> call,int status=401){db.ChangeTracker.Clear();try{await call();throw new InvalidOperationException("Expected failure");}catch(FirebaseLoginFailure e){Need(e.Status==status,"rejected "+e.Code+" "+status);}}
  Guid Sid(SessionTokens t)=>Guid.Parse(t.RefreshToken.Split('.')[0]);
  try{
   var u=await User();var first=await Service().Create(u,null,default);var second=await Service().Create(u,null,default);
   Need(first.ExpiresIn==900,"API bearer lasts 15 minutes");Need(first.RefreshToken!=second.RefreshToken,"two devices receive different grants");
   var firstId=Sid(first);var row=await db.Set<ApiSession>().AsNoTracking().SingleAsync(s=>s.Id==firstId);
   Need(row.SecretHash.Length==64&&!row.SecretHash.Contains(first.RefreshToken.Split('.')[1]),"SQL stores hash, not raw refresh credential");
   var ticket=options.Get(BearerTokenDefaults.AuthenticationScheme).BearerTokenProtector.Unprotect(first.AccessToken)!;
   Need(ticket.Principal.FindFirstValue("session_id")==row.Id.ToString(),"bearer is bound to SQL device session");
   Need(await Service().Valid(row.Id,default),"new SQL session is valid");
   var refreshed=await Service().Refresh(first.RefreshToken,null,default);
   Need(refreshed.UserId==u.Id.ToString()&&refreshed.Role=="customer","refresh preserves actor and role");
   Need(await db.Set<ApiSession>().CountAsync(s=>s.UserId==u.Id)==2,"refresh never creates extra sessions");
   await Error(async()=>{await Service().Refresh(first.RefreshToken+"x",null,default);});
   await Error(async()=>{await Service().Refresh(Guid.NewGuid()+"."+new string('A',64),null,default);});
   var deviceId=Guid.NewGuid();db.Add(new PushDevice{Id=deviceId,UserId=u.Id,BindingId=Guid.NewGuid(),SessionId=Sid(first),SecretHash=new string('A',64),TokenHash=Guid.NewGuid().ToString("N")+Guid.NewGuid().ToString("N"),TokenCipher="fake-test-only",Active=true});await db.SaveChangesAsync();
   await Service().Logout(first.RefreshToken,default);await Service().Logout(first.RefreshToken,default);
   Need(!await db.Set<PushDevice>().AnyAsync(d=>d.Id==deviceId&&d.Active),"logout disables the FCM binding for this session");
   Need(!await Service().Valid(Sid(first),default)&&await Service().Valid(Sid(second),default),"logout revokes only the selected device and is idempotent");
   await Error(async()=>{await Service().Refresh(first.RefreshToken,null,default);});
   await db.Users.Where(x=>x.Id==u.Id).ExecuteUpdateAsync(v=>v.SetProperty(x=>x.SecurityVersion,1));
   Need(!await Service().Valid(Sid(second),default),"SQL password/security change invalidates existing grants");
   await Error(async()=>{await Service().Refresh(second.RefreshToken,null,default);});
   var f=await User();db.Add(new FirebaseIdentity{ProjectId=firebase.ProjectId,Uid=marker,UserId=f.Id,Provider="password",PasswordEnabled=true,VerifiedEmail=firebase.Identity.Email,LinkedAt=clock.Now});await db.SaveChangesAsync();
   var fb=await Service().Create(f,firebase.Identity,default);Need(fb.FirebaseUid==marker&&fb.ProjectId==firebase.ProjectId,"Firebase session records verified project and UID");
   await Error(async()=>{await Service().Refresh(fb.RefreshToken,null,default);});
   var good=firebase.Identity;firebase.Identity=good with{Uid="another-user"};await Error(async()=>{await Service().Refresh(fb.RefreshToken,"fake",default);});
   firebase.Identity=good with{ProjectId="other-project"};await Error(async()=>{await Service().Refresh(fb.RefreshToken,"fake",default);});
   firebase.Identity=good with{EmailVerified=false};await Error(async()=>{await Service().Refresh(fb.RefreshToken,"fake",default);});
   firebase.Identity=good;var renewed=await Service().Refresh(fb.RefreshToken,"fake",default);Need(renewed.UserId==f.Id.ToString(),"valid Firebase refresh keeps same SQL account");
   firebase.Failure=new(503,"firebase_unavailable","test outage");await Error(async()=>{await Service().Refresh(fb.RefreshToken,"fake",default);},503);firebase.Failure=null;
   Need(await Service().Valid(Sid(fb),default),"temporary verifier outage does not delete SQL session");
   firebase.Active=false;Need(!await Service().Valid(Sid(fb),default),"Firebase revocation disables existing API session");firebase.Active=true;
   Need(!await Service().Valid(Sid(fb),default),"revoked session does not revive after Firebase becomes available");
   var next=await Service().Create(f,good,default);var extra=await Service().Create(f,good,default);
   var allDevice=Guid.NewGuid();db.Add(new PushDevice{Id=allDevice,UserId=f.Id,BindingId=Guid.NewGuid(),SessionId=Sid(next),SecretHash=new string('B',64),Active=true});await db.SaveChangesAsync();
   await Service().LogoutAll(f.Id,0,default);
   Need(!await db.Set<PushDevice>().AnyAsync(d=>d.UserId==f.Id&&d.Active),"logout all clears active FCM registrations");Need(firebase.Revokes==1,"logout all revokes Firebase refresh tokens through Admin SDK");
   Need(!await Service().Valid(Sid(next),default)&&!await Service().Valid(Sid(extra),default),"logout all disables every device");
   await Error(async()=>{await Service().Refresh(next.RefreshToken,"fake",default);});
   var owner=await User("owner");var staff=await User("employee");db.Add(new StaffProfile{UserId=staff.Id,OwnerId=owner.Id});await db.SaveChangesAsync();
   var employee=await Service().Create(staff,null,default);await db.Users.Where(x=>x.Id==owner.Id).ExecuteUpdateAsync(v=>v.SetProperty(x=>x.Active,false));
   Need(!await Service().Valid(Sid(employee),default),"employee session ends when employer is locked");
   var exp=await User();var expiring=await Service().Create(exp,null,default);clock.Now=clock.Now.AddDays(8);
   Need(!await Service().Valid(Sid(expiring),default),"absolute seven day expiry prevents endless renewal");
   await Error(async()=>{await Service().Refresh(expiring.RefreshToken,null,default);});
   Console.WriteLine($"Completed {checks} session lifecycle SQL checks. No Firebase account was contacted.");
  }finally{
   db.ChangeTracker.Clear();var all=ids.ToArray();
   await db.Set<PushDevice>().Where(d=>all.Contains(d.UserId)).ExecuteDeleteAsync();
   await db.Set<ApiSession>().Where(s=>all.Contains(s.UserId)).ExecuteDeleteAsync();await db.Set<FirebaseIdentity>().Where(s=>all.Contains(s.UserId)).ExecuteDeleteAsync();
   await db.Set<LiveChange>().Where(s=>s.UserId!=null&&all.Contains(s.UserId.Value)).ExecuteDeleteAsync();await db.StaffProfiles.Where(s=>all.Contains(s.UserId)).ExecuteDeleteAsync();await db.Users.Where(s=>all.Contains(s.Id)).ExecuteDeleteAsync();
  }
 }
}
